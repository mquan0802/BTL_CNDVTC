import { randomUUID } from 'node:crypto';
import { Injectable, Logger } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { runOnTransactionCommit } from 'typeorm-transactional';
import { MANDATORY_TYPES, NotificationType, ttlMsOf } from './constants/notification-type.constant';
import { NotificationEntity } from './entities/notification.entity';
import { NotificationDispatcherService } from './notification-dispatcher.service';

export interface EnqueueInput {
  type: NotificationType;
  recipientIds: string[];
  title: string;
  body: string;
  /** Tham số deep link. Giá trị phải là chuỗi (ràng buộc của FCM `data`). */
  data?: Record<string, string>;
}

/**
 * Cỡ mẻ ghi (QĐ-16). Không bị ép bởi trần 65.535 tham số của Postgres (1.000 dòng × 7 cột = 7.000) mà
 * chọn cho thoải mái bộ nhớ và độ dài câu lệnh — xem Mục 4.5 của spec.
 */
const CHUNK = 1000;

/**
 * Xếp hàng delivery, lọc cài đặt NGAY TRONG câu ghi — dữ liệu không rời máy chủ CSDL (spec Mục 4.2).
 * Vế `OR type = ANY($2)` là lớp thứ hai cho loại bắt buộc: một dòng cài đặt rác không được phép
 * tắt thông báo nhắc nợ. `ON CONFLICT DO NOTHING` làm câu này an toàn khi chạy lại.
 */
const DELIVERY_SQL = `
  INSERT INTO notification_deliveries (notification_id, channel_key, status, next_attempt_at)
  SELECT n.id, c.key, 'PENDING', now()
  FROM notifications n
  CROSS JOIN notification_channels c
  LEFT JOIN notification_preferences p
    ON p.user_id = n.user_id AND p.channel_key = c.key AND p.type = n.type
  WHERE n.id = ANY($1::uuid[])
    AND c.enabled
    AND (COALESCE(p.enabled, true) OR n.type = ANY($2::text[]))
  ON CONFLICT (notification_id, channel_key) DO NOTHING
  RETURNING id
`;

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(
    @InjectRepository(NotificationEntity) private readonly notificationRepo: Repository<NotificationEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly dispatcher: NotificationDispatcherService
  ) {}

  /**
   * ĐIỂM VÀO DUY NHẤT cho mọi module nghiệp vụ (QĐ-14). KHÔNG BAO GIỜ ném lỗi.
   *
   * Nhận một HÀM dựng nội dung chứ không nhận dữ liệu đã dựng sẵn: nếu điểm gọi tự tra thành viên nhóm
   * hay tên người dùng trước khi gọi, một truy vấn lỗi ở bước chuẩn bị đó vẫn ném thẳng vào request
   * nghiệp vụ. Với hàm, mọi truy vấn phụ nằm sau `.catch`.
   *
   * Khuôn của `LedgerService.appendAfterCommit`: `runOnTransactionCommit` ném lỗi đồng bộ khi gọi ngoài
   * `@Transactional()`; khi đó không có transaction nào để chờ, `save()` đứng trước đã commit xong nên
   * chạy luôn là đúng thời điểm.
   *
   * ponytail: nếu tiến trình chết đúng giữa lúc commit và lúc ghi dòng thì thông báo mất im lặng (spec
   * Mục 8.1). Cửa sổ cỡ micro-giây, và hướng hỏng đúng chiều — mất một thông báo nhẹ hơn hẳn việc bắn
   * thông báo về dữ liệu đã rollback. Cần chữa thì thêm lượt quét đối soát.
   */
  notifyAfterCommit(build: () => Promise<EnqueueInput[]>): void {
    const fire = () => {
      // Promise.resolve().then(build): thunk ném ĐỒNG BỘ cũng thành promise reject, không văng ra ngoài.
      void Promise.resolve()
        .then(build)
        .then((inputs) => this.enqueueAll(inputs))
        .catch((error: unknown) => this.logger.error('Xếp hàng thông báo thất bại', error));
    };
    try {
      runOnTransactionCommit(fire);
    } catch {
      fire();
    }
  }

  /**
   * Ghi hộp thư + xếp hàng delivery cho một danh sách người nhận, chia mẻ. Không ném: mẻ nào hỏng thì
   * ghi log rồi chạy tiếp mẻ sau, và kết quả trả về là số dòng GHI ĐƯỢC THẬT.
   */
  async enqueue(input: EnqueueInput): Promise<{ inbox: number; push: number }> {
    const recipientIds = [...new Set(input.recipientIds)];
    const total = { inbox: 0, push: 0 };
    for (let i = 0; i < recipientIds.length; i += CHUNK) {
      const chunk = await this.insertChunk(input, recipientIds.slice(i, i + CHUNK));
      total.inbox += chunk.inbox;
      total.push += chunk.push;
    }
    return total;
  }

  /**
   * Thông báo hệ thống tới mọi người dùng đang hoạt động (spec Mục 9.2). CỐ Ý không bọc cả đợt trong một
   * transaction: ghi được 499 dòng rồi dòng 500 hỏng mà rollback cả 499 là đổi một hỏng nhỏ lấy một hỏng
   * to — với broadcast, thành công một phần tốt hơn hẳn thất bại toàn phần.
   *
   * Đọc id theo con trỏ (keyset), mỗi lần ≤1.000 id vào bộ nhớ, rồi đi qua đúng đường `enqueue` — không
   * viết thêm một đường ghi thứ hai.
   */
  async broadcast(title: string, body: string): Promise<{ inbox: number; push: number }> {
    const total = { inbox: 0, push: 0 };
    let after = '00000000-0000-0000-0000-000000000000';
    for (;;) {
      const rows = await this.ds.query<{ id: string }[]>(
        `SELECT id FROM users WHERE status = 'ACTIVE' AND id > $1::uuid ORDER BY id LIMIT $2`,
        [after, CHUNK]
      );
      if (rows.length === 0) break;
      const chunk = await this.enqueue({
        type: 'SYSTEM_ANNOUNCEMENT',
        recipientIds: rows.map((row) => row.id),
        title,
        body
      });
      total.inbox += chunk.inbox;
      total.push += chunk.push;
      after = rows[rows.length - 1].id;
    }
    void this.dispatcher.drain();
    return total;
  }

  private async enqueueAll(inputs: EnqueueInput[]): Promise<void> {
    for (const input of inputs) await this.enqueue(input);
    if (inputs.length > 0) void this.dispatcher.drain();
  }

  private async insertChunk(input: EnqueueInput, userIds: string[]): Promise<{ inbox: number; push: number }> {
    const expiresAt = new Date(Date.now() + ttlMsOf(input.type));
    // id sinh ở đây để INSERT mảng xong là biết ngay id, không phải đọc lại.
    const rows = userIds.map((userId) => ({
      id: randomUUID(),
      userId,
      type: input.type,
      title: input.title,
      body: input.body,
      data: input.data ?? {},
      expiresAt
    }));

    try {
      await this.notificationRepo.insert(rows); // một câu INSERT nhiều VALUES — KHÔNG phải save(mảng)
    } catch (error) {
      this.logger.error(`Ghi hộp thư thất bại (${rows.length} người nhận, loại ${input.type})`, error);
      return { inbox: 0, push: 0 };
    }

    try {
      const created = await this.ds.query<{ id: string }[]>(DELIVERY_SQL, [
        rows.map((r) => r.id),
        [...MANDATORY_TYPES]
      ]);
      return { inbox: rows.length, push: created.length };
    } catch (error) {
      // Xuống cấp lành: mất tiếng chuông, không mất thông tin — người dùng vẫn thấy tin trong hộp thư.
      this.logger.error('Xếp hàng gửi thất bại — người dùng vẫn thấy tin trong hộp thư', error);
      return { inbox: rows.length, push: 0 };
    }
  }
}
