import { HttpStatus, Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { PushAdapter } from './channels/push.adapter';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import { ttlMsOf } from './constants/notification-type.constant';
import { AnnouncementResponseDto, CreateAnnouncementDto, UpdateAnnouncementDto } from './dto/announcement.dto';
import { AnnouncementEntity, AnnouncementStatus } from './entities/announcement.entity';
import { InboxRow, NotificationsService } from './notifications.service';

const LIST_LIMIT = 50;

const ORDER = {
  DRAFT: { updatedAt: 'DESC' },
  SCHEDULED: { sendAt: 'ASC' },
  SENT: { sentAt: 'DESC' }
} as const;

/** Token của một mẻ người nhận, trừ người đã tắt thông báo hệ thống ở kênh PUSH. */
const TOKENS_SQL = `
  SELECT t.user_id, t.token FROM device_tokens t
  WHERE t.user_id = ANY($1::uuid[])
    AND NOT EXISTS (
      SELECT 1 FROM notification_preferences p
      WHERE p.user_id = t.user_id AND p.channel_key = 'PUSH' AND p.type = 'SYSTEM_ANNOUNCEMENT' AND NOT p.enabled
    )
`;

interface Claimed {
  id: string;
  title: string;
  body: string;
}

const toDto = (a: AnnouncementEntity): AnnouncementResponseDto => ({
  id: a.id,
  title: a.title,
  body: a.body,
  status: a.status,
  sendAt: a.sendAt?.toISOString() ?? null,
  sentAt: a.sentAt?.toISOString() ?? null,
  pushedCount: a.pushedCount ?? null,
  failedCount: a.failedCount ?? null,
  createdAt: a.createdAt.toISOString(),
  updatedAt: a.updatedAt.toISOString()
});

/**
 * Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12). MỌI chuyển trạng thái là MỘT câu `UPDATE`
 * có điều kiện trạng thái trong `WHERE` (spec Mục 6.1) — không bao giờ "đọc rồi mới quyết". Không bọc
 * `@Transactional()`: câu nhận việc phải commit trước khi gửi (Mục 6.3).
 */
@Injectable()
export class AnnouncementsService implements OnModuleInit {
  private readonly logger = new Logger(AnnouncementsService.name);

  constructor(
    @InjectRepository(AnnouncementEntity) private readonly repo: Repository<AnnouncementEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly notifications: NotificationsService,
    private readonly push: PushAdapter
  ) {}

  onModuleInit(): void {
    // Render free ngủ thì cron không chạy; thức dậy là gửi bù ngay những thông báo đã quá giờ.
    void this.sendDue();
  }

  async list(status: AnnouncementStatus): Promise<AnnouncementResponseDto[]> {
    const rows = await this.repo.find({ where: { status }, order: ORDER[status], take: LIST_LIMIT });
    return rows.map(toDto);
  }

  async create(userId: string, dto: CreateAnnouncementDto): Promise<AnnouncementResponseDto> {
    const saved = await this.repo.save(
      this.repo.create({ title: dto.title, body: dto.body, status: 'DRAFT', createdBy: userId })
    );
    return this.toDtoById(saved.id);
  }

  async update(id: string, dto: UpdateAnnouncementDto): Promise<AnnouncementResponseDto> {
    await this.transition(id, ['DRAFT', 'SCHEDULED'], `title = COALESCE($3, title), body = COALESCE($4, body)`, [
      dto.title ?? null,
      dto.body ?? null
    ]);
    return this.toDtoById(id);
  }

  async remove(id: string): Promise<void> {
    const [rows] = await this.ds.query<[{ id: string }[], number]>(
      `DELETE FROM announcements WHERE id = $1 AND status = 'DRAFT' RETURNING id`,
      [id]
    );
    if (rows.length === 0) throw await this.rejection(id);
  }

  async schedule(id: string, sendAtIso: string): Promise<AnnouncementResponseDto> {
    const sendAt = new Date(sendAtIso);
    if (sendAt.getTime() <= Date.now()) {
      throw new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_SEND_AT_PAST,
        'Giờ hẹn phải ở tương lai — muốn gửi luôn thì bấm "Gửi ngay"'
      );
    }
    await this.transition(id, ['DRAFT', 'SCHEDULED'], `status = 'SCHEDULED', send_at = $3`, [sendAt]);
    return this.toDtoById(id);
  }

  async unschedule(id: string): Promise<AnnouncementResponseDto> {
    await this.transition(id, ['SCHEDULED'], `status = 'DRAFT', send_at = NULL`);
    return this.toDtoById(id);
  }

  /** Gửi ngay từ nháp hoặc từ thông báo đã hẹn. Trả lời ngay sau khi nhận việc; việc gửi chạy nền. */
  async sendNow(id: string): Promise<AnnouncementResponseDto> {
    const [rows] = await this.ds.query<[Claimed[], number]>(
      `UPDATE announcements SET status = 'SENT', sent_at = now(), send_at = NULL, updated_at = now()
       WHERE id = $1 AND status IN ('DRAFT', 'SCHEDULED')
       RETURNING id, title, body`,
      [id]
    );
    if (rows.length === 0) throw await this.rejection(id);
    void this.deliver(rows[0]);
    return this.toDtoById(id);
  }

  /**
   * Cron mỗi phút: nhận mọi thông báo đã tới giờ rồi gửi lần lượt. `ids` CHỈ để test giới hạn phạm vi trên
   * DB dùng chung — cron và onModuleInit luôn gọi không tham số. Không bao giờ ném.
   */
  @Cron('* * * * *', { name: 'announcements', waitForCompletion: true })
  async sendDue(ids?: string[]): Promise<void> {
    try {
      const [rows] = await this.ds.query<[Claimed[], number]>(
        `UPDATE announcements SET status = 'SENT', sent_at = now(), updated_at = now()
         WHERE status = 'SCHEDULED' AND send_at <= now() AND ($1::uuid[] IS NULL OR id = ANY($1::uuid[]))
         RETURNING id, title, body`,
        [ids ?? null]
      );
      for (const row of rows) await this.deliver(row);
    } catch (error) {
      this.logger.error('Quét thông báo hẹn giờ thất bại', error);
    }
  }

  /**
   * Gửi một thông báo ĐÃ NHẬN VIỆC: ghi hộp thư mọi người, đẩy thẳng qua FCM theo từng mẻ, rồi ghi số
   * đếm MỘT lần (spec Mục 4.1). Chỉ gọi với dòng vừa trả về từ câu nhận việc. Không bao giờ ném.
   */
  async deliver(a: Claimed): Promise<void> {
    const totals = { pushed: 0, failed: 0 };
    const errorCodes = new Map<string, number>();
    try {
      const pushOn = await this.pushEnabled();
      if (!pushOn) this.logger.warn(`Kênh PUSH đang tắt hoặc chưa cấu hình — thông báo ${a.id} chỉ vào hộp thư`);
      const ttlMs = ttlMsOf('SYSTEM_ANNOUNCEMENT');

      await this.notifications.broadcast(a.title, a.body, async (rows: InboxRow[]) => {
        if (!pushOn) return;
        const tokens = await this.ds.query<{ user_id: string; token: string }[]>(TOKENS_SQL, [
          rows.map((r) => r.userId)
        ]);
        if (tokens.length === 0) return;
        const inboxIdOf = new Map(rows.map((r) => [r.userId, r.id]));
        const result = await this.push.sendToTokens(
          tokens.map((t) => ({
            token: t.token,
            title: a.title,
            body: a.body,
            // App cần id dòng hộp thư của CHÍNH người nhận để bấm vào là đánh dấu đúng tin đã đọc.
            data: { notificationId: inboxIdOf.get(t.user_id) },
            ttlMs
          }))
        );
        totals.pushed += result.success;
        totals.failed += result.failure;
        for (const [code, n] of result.errorCodes) errorCodes.set(code, (errorCodes.get(code) ?? 0) + n);
        if (result.deadTokens.length > 0) {
          await this.ds.query(`DELETE FROM device_tokens WHERE token = ANY($1::text[])`, [result.deadTokens]);
        }
      });

      // Gộp theo mã: credential sai thì không được ghi hàng nghìn dòng log giống hệt nhau.
      for (const [code, n] of errorCodes) this.logger.error(`Đẩy thông báo hệ thống ${a.id} lỗi: ${code} (${n} tin)`);
      await this.ds.query(`UPDATE announcements SET pushed_count = $2, failed_count = $3 WHERE id = $1`, [
        a.id,
        totals.pushed,
        totals.failed
      ]);
    } catch (error) {
      // Số đếm để null → app hiện "Không có số liệu" (spec Mục 6.3). Không gửi lại: thà thiếu còn hơn trùng.
      this.logger.error(`Gửi thông báo hệ thống ${a.id} thất bại`, error);
    }
  }

  private async pushEnabled(): Promise<boolean> {
    if (!this.push.isReady()) return false;
    const [row] = await this.ds.query<{ enabled: boolean }[]>(
      `SELECT enabled FROM notification_channels WHERE key = 'PUSH'`
    );
    return row?.enabled === true;
  }

  /**
   * Một câu UPDATE có điều kiện trạng thái. `set` chỉ là hằng chuỗi trong file này — không bao giờ ghép
   * dữ liệu người dùng vào; dữ liệu đi qua `params` ($3, $4…).
   */
  private async transition(id: string, allowed: AnnouncementStatus[], set: string, params: unknown[] = []) {
    const [rows] = await this.ds.query<[{ id: string }[], number]>(
      `UPDATE announcements SET ${set}, updated_at = now()
       WHERE id = $1 AND status = ANY($2::text[]) RETURNING id`,
      [id, allowed, ...params]
    );
    if (rows.length === 0) throw await this.rejection(id);
  }

  /** UPDATE trả 0 dòng → đọc lại CHỈ để chọn mã lỗi (spec Mục 6.2), không quyết định gì khác. */
  private async rejection(id: string): Promise<BusinessException> {
    const row = await this.repo.findOne({ where: { id }, select: { id: true, status: true } });
    if (!row) {
      return new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_NOT_FOUND,
        'Không tìm thấy thông báo',
        HttpStatus.NOT_FOUND
      );
    }
    if (row.status === 'SENT') {
      return new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_ALREADY_SENT,
        'Thông báo này đã được gửi (có thể vừa gửi theo lịch)',
        HttpStatus.CONFLICT
      );
    }
    return new BusinessException(
      NotificationErrorCode.ANNOUNCEMENT_INVALID_STATE,
      row.status === 'SCHEDULED' ? 'Thông báo đang hẹn giờ — bỏ hẹn trước khi xoá' : 'Thông báo chưa được hẹn giờ',
      HttpStatus.CONFLICT
    );
  }

  private async toDtoById(id: string): Promise<AnnouncementResponseDto> {
    return toDto(await this.repo.findOneByOrFail({ id }));
  }
}
