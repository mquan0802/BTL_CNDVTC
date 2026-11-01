import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource, QueryFailedError } from 'typeorm';
import { createIntegrationModule, seedGroup } from 'src/test-support/integration-module';

describe('Lược đồ cổng lắng nghe (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const insertEvent = (key: string | null) =>
    ds.query(
      `INSERT INTO webhook_events (idempotency_key, ref_code, raw_payload, signature, failure_reason)
       VALUES ($1, '', '{}', '', 'BAD_SIGNATURE')`,
      [key]
    );

  it('webhook_events: nhiều dòng bị từ chối (khoá NULL) cùng tồn tại, khoá thật vẫn UNIQUE', async () => {
    await insertEvent(null);
    await insertEvent(null);
    const key = randomUUID();
    await insertEvent(key);

    await expect(insertEvent(key)).rejects.toBeInstanceOf(QueryFailedError);
  });

  it('bank_rules: có mẫu tiền ra thì bắt buộc có văn bản mẫu tiền ra; code là UNIQUE', async () => {
    const code = `T_${randomUUID().slice(0, 8)}`;
    const insert = (debitSample: string | null) =>
      ds.query(
        `INSERT INTO bank_rules (code, label, channel, package_name, credit_amount_pattern,
                                 debit_amount_pattern, sample_text, debit_sample_text)
         VALUES ($1, 'x', 'PUSH', 'vn.test', 'a(b)', 'c(d)', 'mau', $2)`,
        [code, debitSample]
      );

    await expect(insert(null)).rejects.toBeInstanceOf(QueryFailedError);
    await insert('mau tien ra');
    await expect(insert('mau tien ra')).rejects.toBeInstanceOf(QueryFailedError);
  });

  it('listener_devices: id tự sinh, revoked_at mặc định NULL', async () => {
    const { userIds } = await seedGroup(ds, 1);
    const [row] = await ds.query<{ id: string; revokedAt: Date | null }[]>(
      `INSERT INTO listener_devices (user_id, label) VALUES ($1, 'Máy test') RETURNING id, revoked_at AS "revokedAt"`,
      [userIds[0]]
    );

    expect(row.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(row.revokedAt).toBeNull();
  });

  it('listener_device_users: một tài khoản gắn một thiết bị đúng một lần; xoá thiết bị thì xoá liên kết', async () => {
    const { userIds } = await seedGroup(ds, 1);
    const [device] = await ds.query<{ id: string }[]>(
      `INSERT INTO listener_devices (user_id, label) VALUES ($1, 'Máy test') RETURNING id`,
      [userIds[0]]
    );
    const link = () =>
      ds.query(`INSERT INTO listener_device_users (device_id, user_id) VALUES ($1, $2)`, [device.id, userIds[0]]);

    await link();
    await expect(link()).rejects.toBeInstanceOf(QueryFailedError);

    await ds.query(`DELETE FROM listener_devices WHERE id = $1`, [device.id]);
    const [{ count }] = await ds.query<{ count: string }[]>(
      `SELECT COUNT(*) AS count FROM listener_device_users WHERE device_id = $1`,
      [device.id]
    );
    expect(Number(count)).toBe(0);
  });
});
