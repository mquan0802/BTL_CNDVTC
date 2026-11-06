import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';

describe('Lược đồ thông báo — Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  async function newUser(): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO users (email, username) VALUES ($1, 'u') RETURNING id`,
      [`u-${randomUUID()}@test.local`]
    );
    return row.id;
  }

  async function newNotification(userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO notifications (user_id, type, title, body, expires_at)
       VALUES ($1, 'EXPENSE_CREATED', 't', 'b', now() + interval '1 hour') RETURNING id`,
      [userId]
    );
    return row.id;
  }

  it('seed sẵn kênh PUSH đang bật', async () => {
    const rows = await ds.query<{ key: string; enabled: boolean }[]>(
      `SELECT key, enabled FROM notification_channels WHERE key = 'PUSH'`
    );
    expect(rows).toEqual([{ key: 'PUSH', enabled: true }]);
  });

  it('delivery chỉ nhận năm trạng thái đã định nghĩa', async () => {
    const notificationId = await newNotification(await newUser());
    await expect(
      ds.query(
        `INSERT INTO notification_deliveries (notification_id, channel_key, status) VALUES ($1, 'PUSH', 'BOGUS')`,
        [notificationId]
      )
    ).rejects.toThrow(/CHK_notification_deliveries_status/);
  });

  it('mỗi thông báo chỉ có một delivery trên mỗi kênh', async () => {
    const notificationId = await newNotification(await newUser());
    const insert = () =>
      ds.query(`INSERT INTO notification_deliveries (notification_id, channel_key) VALUES ($1, 'PUSH')`, [
        notificationId
      ]);
    await insert();
    await expect(insert()).rejects.toThrow(/UQ_notification_deliveries_notification_channel/);
  });

  it('token thiết bị là duy nhất toàn hệ thống — một máy không thể thuộc hai tài khoản cùng lúc', async () => {
    const [a, b] = [await newUser(), await newUser()];
    const token = `tok-${randomUUID()}`;
    const insert = (userId: string) =>
      ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'android')`, [userId, token]);
    await insert(a);
    await expect(insert(b)).rejects.toThrow(/UQ_device_tokens_token/);
  });

  it('xoá người dùng thì xoá theo token, hộp thư và delivery của họ', async () => {
    const userId = await newUser();
    const notificationId = await newNotification(userId);
    await ds.query(`INSERT INTO notification_deliveries (notification_id, channel_key) VALUES ($1, 'PUSH')`, [
      notificationId
    ]);
    await ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'ios')`, [
      userId,
      `t-${randomUUID()}`
    ]);

    await ds.query(`DELETE FROM users WHERE id = $1`, [userId]);

    const [{ n }] = await ds.query<{ n: string }[]>(
      `SELECT (SELECT count(*) FROM notification_deliveries WHERE notification_id = $1)
            + (SELECT count(*) FROM notifications WHERE user_id = $2)
            + (SELECT count(*) FROM device_tokens WHERE user_id = $2) AS n`,
      [notificationId, userId]
    );
    expect(n).toBe('0');
  });
});
