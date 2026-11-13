import { Inject, Injectable, Logger } from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { InjectDataSource } from '@nestjs/typeorm';
import { DataSource } from 'typeorm';
import {
  CHANNEL_ADAPTERS,
  ChannelAdapter,
  ChannelSendItem,
  ChannelSendResult
} from './channels/channel-adapter.interface';
import { BACKOFF_SECONDS, MAX_ATTEMPTS } from './push-error';

/** Trần của một lệnh gửi FCM; cũng là cỡ mẻ nhận việc. */
const CLAIM_BATCH = 500;

/**
 * Nhận việc (QĐ-15): MỘT câu lệnh tự commit, vừa lấy ra vừa đánh dấu. Chỉ SELECT rồi commit là nhả
 * khoá mà không để lại dấu vết — dòng vẫn PENDING và vẫn tới hạn nên lượt sau lại lấy trúng và gửi trùng.
 * Đẩy `next_attempt_at` tới mốc backoff kế tiếp chính là cái dấu đó, và cũng là thứ khiến tiến trình
 * chết giữa chừng tự được thử lại — không cần trạng thái SENDING hay job dọn dòng kẹt.
 *
 * `COALESCE(..., 1800)`: dòng đã nhận 5 lần mà chưa ghi được kết quả sẽ được nhận lần 6; mảng chỉ có 5
 * phần tử nên `[6]` là NULL, mà `next_attempt_at` NOT NULL — thiếu COALESCE thì câu này hỏng với MỌI lượt.
 *
 * `expired` và `ttl_ms` tính bằng `now()` CỦA POSTGRES, cùng đồng hồ đã đặt `expires_at` — không so với
 * `Date.now()` của server ứng dụng. Hai máy khác nhau thì đồng hồ lệch nhau (đo được Neon nhanh hơn máy
 * dev 2,2 giây): so lệch đồng hồ là gửi một tin đã hết hạn, hoặc khai TTL sai cho FCM.
 */
const CLAIM_SQL = `
  WITH claimed AS (
    UPDATE notification_deliveries d
    SET attempts = d.attempts + 1,
        next_attempt_at = now() + make_interval(secs => COALESCE(($1::int[])[d.attempts + 1], 1800))
    WHERE d.id IN (
      SELECT id FROM notification_deliveries
      WHERE status = 'PENDING' AND next_attempt_at <= now()
        AND channel_key IN (SELECT key FROM notification_channels WHERE enabled)
      ORDER BY next_attempt_at
      LIMIT $2
      FOR UPDATE SKIP LOCKED
    )
    RETURNING d.id, d.notification_id, d.channel_key, d.attempts
  )
  SELECT c.id, c.notification_id, c.channel_key, c.attempts, n.user_id, n.title, n.body, n.data, n.read_at,
         n.expires_at <= now() AS expired,
         GREATEST(1000, extract(epoch FROM n.expires_at - now()) * 1000)::int AS ttl_ms
  FROM claimed c JOIN notifications n ON n.id = c.notification_id
`;

interface ClaimedRow {
  id: string;
  notification_id: string;
  channel_key: string;
  attempts: number;
  user_id: string;
  title: string;
  body: string;
  data: Record<string, string>;
  read_at: Date | null;
  expired: boolean;
  /** Mili-giây còn lại tới `expires_at`, tối thiểu 1.000 (FCM cần TTL dương). `int` đủ: hạn dài nhất 7 ngày. */
  ttl_ms: number;
}

type FinalStatus = 'FAILED' | 'EXPIRED' | 'SKIPPED';

interface FinalRow {
  id: string;
  status: FinalStatus;
  error: string | null;
}

@Injectable()
export class NotificationDispatcherService {
  private readonly logger = new Logger(NotificationDispatcherService.name);
  private isDraining = false;

  constructor(
    @InjectDataSource() private readonly ds: DataSource,
    @Inject(CHANNEL_ADAPTERS) private readonly adapters: ChannelAdapter[]
  ) {}

  /** Lưới an toàn (QĐ-3): nhặt những dòng mà lời gọi trực tiếp sau commit đã lỡ. */
  @Cron(CronExpression.EVERY_30_SECONDS)
  async tick(): Promise<void> {
    // Lớp 4 của spec Mục 7.2: lỗi ném ra từ một @Cron async không ai bắt là unhandledRejection.
    try {
      await this.drain();
    } catch (error) {
      this.logger.error('Lượt quét thông báo hỏng', error);
    }
  }

  /**
   * Vòng rút cạn (QĐ-4): chạy liên tục tới khi hết dòng tới hạn. KHÔNG BAO GIỜ ném lỗi.
   *
   * ponytail: cờ `isDraining` hiện chỉ để hai vòng khỏi cùng gõ cửa DB — chống gửi trùng là việc của
   * câu nhận việc nguyên tử. Chạy nhiều instance thì mỗi instance một cờ, và `SKIP LOCKED` lo phần còn lại.
   */
  async drain(): Promise<void> {
    if (this.isDraining) return;
    this.isDraining = true;
    try {
      for (;;) {
        const claimed = await this.claim();
        if (claimed.length === 0) break;
        await this.process(claimed);
      }
    } catch (error) {
      this.logger.error('Vòng rút cạn thông báo hỏng', error);
    } finally {
      // Quên nhả cờ thì một lỗi duy nhất làm cổng ngừng gửi vĩnh viễn mà không có dấu hiệu gì.
      this.isDraining = false;
    }
  }

  private claim(): Promise<ClaimedRow[]> {
    return this.ds.query<ClaimedRow[]>(CLAIM_SQL, [[...BACKOFF_SECONDS], CLAIM_BATCH]);
  }

  private async process(rows: ClaimedRow[]): Promise<void> {
    const final: FinalRow[] = [];
    const sent: string[] = [];
    const deadTokens: string[] = [];
    const byChannel = new Map<string, ClaimedRow[]>();

    for (const row of rows) {
      if (row.attempts > MAX_ATTEMPTS) final.push({ id: row.id, status: 'FAILED', error: 'MAX_ATTEMPTS' });
      else if (row.expired) final.push({ id: row.id, status: 'EXPIRED', error: null });
      else if (row.read_at !== null)
        final.push({ id: row.id, status: 'SKIPPED', error: null }); // QĐ-13
      else byChannel.set(row.channel_key, [...(byChannel.get(row.channel_key) ?? []), row]);
    }

    const permanentByCode = new Map<string, number>();

    for (const [channelKey, group] of byChannel) {
      const adapter = this.adapters.find((a) => a.key === channelKey);
      if (!adapter || !adapter.isReady()) {
        for (const row of group) {
          final.push({ id: row.id, status: 'FAILED', error: `${channelKey}_ADAPTER_UNAVAILABLE` });
        }
        continue;
      }

      const results = await this.sendGroup(adapter, group);
      const attemptsById = new Map(group.map((row) => [row.id, row.attempts]));

      for (const result of results) {
        deadTokens.push(...result.deadTargets);
        if (result.outcome === 'SENT') {
          sent.push(result.deliveryId);
        } else if (result.outcome === 'PERMANENT') {
          final.push({ id: result.deliveryId, status: 'FAILED', error: result.error });
          // NO_TOKEN không phải lỗi (spec Mục 5.4): người chưa cài app — broadcast sẽ có hàng nghìn dòng như vậy.
          if (result.error !== 'NO_TOKEN') {
            permanentByCode.set(result.error, (permanentByCode.get(result.error) ?? 0) + 1);
          }
        } else if (attemptsById.get(result.deliveryId) >= MAX_ATTEMPTS) {
          // Thoáng qua ở lần cuối: không còn lần sau để mốc đã đặt sẵn trỏ tới → phải ghi FAILED.
          final.push({ id: result.deliveryId, status: 'FAILED', error: result.error ?? 'MAX_ATTEMPTS' });
        }
        // Thoáng qua ở lần 1–4: KHÔNG ghi gì. Mốc thử lại đã được đặt lúc nhận việc.
      }
    }

    // Gộp theo mã lỗi: broadcast mà credential sai thì không được ghi 5.000 dòng log giống hệt nhau.
    for (const [code, count] of permanentByCode) {
      this.logger.error(`Gửi thông báo thất bại vĩnh viễn: ${code} (${count} delivery)`);
    }

    await this.record(sent, final, deadTokens);
  }

  private async sendGroup(adapter: ChannelAdapter, group: ClaimedRow[]): Promise<ChannelSendResult[]> {
    const targets = await this.loadTargets(group.map((row) => row.user_id));
    const items: ChannelSendItem[] = group.map((row) => ({
      deliveryId: row.id,
      userId: row.user_id,
      title: row.title,
      body: row.body,
      // Gói tin mang id dòng hộp thư để app đánh dấu ĐÚNG dòng đó đã đọc khi người dùng bấm vào thông báo.
      data: { ...row.data, notificationId: row.notification_id },
      ttlMs: row.ttl_ms,
      targets: targets.get(row.user_id) ?? []
    }));

    try {
      return await adapter.send(items);
    } catch (error) {
      // Adapter ném ra là bug của adapter chứ không phải phán quyết về từng người → coi là thoáng qua.
      this.logger.error(`Adapter ${adapter.key} ném lỗi`, error);
      return items.map((item) => ({
        deliveryId: item.deliveryId,
        outcome: 'TRANSIENT' as const,
        error: 'ADAPTER_THREW',
        deadTargets: []
      }));
    }
  }

  private async loadTargets(userIds: string[]): Promise<Map<string, string[]>> {
    const rows = await this.ds.query<{ user_id: string; token: string }[]>(
      `SELECT user_id, token FROM device_tokens WHERE user_id = ANY($1::uuid[])`,
      [userIds]
    );
    const byUser = new Map<string, string[]>();
    for (const row of rows) byUser.set(row.user_id, [...(byUser.get(row.user_id) ?? []), row.token]);
    return byUser;
  }

  /**
   * Ghi kết quả theo MẺ (QĐ-16): tối đa ba câu lệnh cho cả 500 dòng.
   * ponytail: ghi kết quả hỏng sau khi FCM đã gửi thì dòng vẫn PENDING và sẽ được gửi lại — chấp nhận
   * "ít nhất một lần". Chống trùng tuyệt đối cần FCM idempotency key, chưa đáng ở quy mô này.
   */
  private async record(sent: string[], final: FinalRow[], deadTokens: string[]): Promise<void> {
    if (sent.length > 0) {
      await this.ds.query(
        `UPDATE notification_deliveries SET status = 'SENT', sent_at = now(), last_error = NULL
         WHERE id = ANY($1::uuid[])`,
        [sent]
      );
    }
    if (final.length > 0) {
      await this.ds.query(
        `UPDATE notification_deliveries d SET status = v.status, last_error = v.err
         FROM unnest($1::uuid[], $2::text[], $3::text[]) AS v(id, status, err)
         WHERE d.id = v.id`,
        [final.map((f) => f.id), final.map((f) => f.status), final.map((f) => f.error)]
      );
    }
    if (deadTokens.length > 0) {
      await this.ds.query(`DELETE FROM device_tokens WHERE token = ANY($1::text[])`, [deadTokens]);
    }
  }
}
