import { randomUUID } from 'node:crypto';
import { DataSource } from 'typeorm';

export async function seedUser(ds: DataSource): Promise<string> {
  const [row] = await ds.query<{ id: string }[]>(`INSERT INTO users (email, username) VALUES ($1, 'u') RETURNING id`, [
    `u-${randomUUID()}@test.local`
  ]);
  return row.id;
}

export interface SeedDeliveryOptions {
  userId: string;
  type?: string;
  /** Đã đọc hay chưa (QĐ-13). */
  readAt?: Date | null;
  /** Còn bao lâu nữa hết hạn; số âm = đã quá hạn. */
  expiresInMs?: number;
  attempts?: number;
  status?: string;
  /** Mặc định: đã tới hạn từ 5 giây trước. */
  nextAttemptAt?: Date;
}

/** Tạo một thông báo kèm một delivery PUSH bằng SQL thô. */
export async function seedDelivery(
  ds: DataSource,
  o: SeedDeliveryOptions
): Promise<{ notificationId: string; deliveryId: string }> {
  const [n] = await ds.query<{ id: string }[]>(
    `INSERT INTO notifications (user_id, type, title, body, data, expires_at, read_at)
     VALUES ($1, $2, 'Tiêu đề', 'Nội dung', '{"groupId":"g1"}'::jsonb, now() + make_interval(secs => $3::float8 / 1000), $4)
     RETURNING id`,
    [o.userId, o.type ?? 'EXPENSE_CREATED', o.expiresInMs ?? 3_600_000, o.readAt ?? null]
  );
  const [d] = await ds.query<{ id: string }[]>(
    `INSERT INTO notification_deliveries (notification_id, channel_key, status, attempts, next_attempt_at)
     VALUES ($1, 'PUSH', $2, $3, $4) RETURNING id`,
    [n.id, o.status ?? 'PENDING', o.attempts ?? 0, o.nextAttemptAt ?? new Date(Date.now() - 5000)]
  );
  return { notificationId: n.id, deliveryId: d.id };
}

export async function seedToken(ds: DataSource, userId: string, token: string): Promise<void> {
  await ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'android')`, [userId, token]);
}

export interface DeliveryRow {
  status: string;
  attempts: number;
  last_error: string | null;
  sent_at: Date | null;
  next_attempt_at: Date;
}

export async function getDelivery(ds: DataSource, id: string): Promise<DeliveryRow> {
  const [row] = await ds.query<DeliveryRow[]>(
    `SELECT status, attempts, last_error, sent_at, next_attempt_at FROM notification_deliveries WHERE id = $1`,
    [id]
  );
  return row;
}

/**
 * n delivery PENDING tới hạn, mỗi cái một người dùng riêng — bằng ba câu lệnh, không vòng lặp.
 * Trả về mẫu LIKE của email để test đếm đúng mẻ của mình (DB dùng chung còn rác của các lần chạy trước).
 */
export async function seedBulkDeliveries(ds: DataSource, n: number): Promise<string> {
  const pattern = `bulk-${randomUUID()}-%`;
  const prefix = pattern.slice(0, -1);
  await ds.query(
    `INSERT INTO users (email, username)
     SELECT $1::text || gen_random_uuid() || '@test.local', 'b' FROM generate_series(1, $2::int)`,
    [prefix, n]
  );
  await ds.query(
    `INSERT INTO notifications (user_id, type, title, body, expires_at)
     SELECT id, 'EXPENSE_CREATED', 't', 'b', now() + interval '1 hour' FROM users WHERE email LIKE $1`,
    [pattern]
  );
  await ds.query(
    `INSERT INTO notification_deliveries (notification_id, channel_key, next_attempt_at)
     SELECT n.id, 'PUSH', now() - interval '5 seconds'
     FROM notifications n JOIN users u ON u.id = n.user_id WHERE u.email LIKE $1`,
    [pattern]
  );
  return pattern;
}
