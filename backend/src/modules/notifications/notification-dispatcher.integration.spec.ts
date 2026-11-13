import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { PostgresQueryRunner } from 'typeorm/driver/postgres/PostgresQueryRunner';
import { FakeChannelAdapter } from 'src/test-support/fake-channel-adapter';
import { createIntegrationModule } from 'src/test-support/integration-module';
import {
  getDelivery,
  seedBulkDeliveries,
  seedDelivery,
  seedToken,
  seedUser
} from 'src/test-support/notification-fixtures';
import { CHANNEL_ADAPTERS } from './channels/channel-adapter.interface';
import { NotificationDispatcherService } from './notification-dispatcher.service';

describe('NotificationDispatcherService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let dispatcher: NotificationDispatcherService;
  let adapter: FakeChannelAdapter;

  beforeAll(async () => {
    adapter = new FakeChannelAdapter();
    moduleRef = await createIntegrationModule({
      providers: [NotificationDispatcherService, { provide: CHANNEL_ADAPTERS, useValue: [adapter] }]
    });
    ds = moduleRef.get(DataSource);
    dispatcher = moduleRef.get(NotificationDispatcherService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  beforeEach(async () => {
    // drain nhận MỌI dòng PENDING trong DB (dùng chung với các test khác) — dọn hàng đợi để test này
    // không dẫm lên dòng PENDING mà test khác để lại. Dòng đã có kết quả cuối thì không ảnh hưởng.
    await ds.query(`DELETE FROM notification_deliveries WHERE status = 'PENDING'`);
    adapter.calls.length = 0;
    adapter.ready = true;
    adapter.decide = () => ({ outcome: 'SENT' });
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('gửi thành công → SENT, có sent_at, attempts = 1', async () => {
    const userId = await seedUser(ds);
    await seedToken(ds, userId, `tok-${userId}`);
    const { deliveryId, notificationId } = await seedDelivery(ds, { userId });

    await dispatcher.drain();

    const row = await getDelivery(ds, deliveryId);
    expect(row).toMatchObject({ status: 'SENT', attempts: 1, last_error: null });
    expect(row.sent_at).toBeInstanceOf(Date);
    expect(adapter.calls[0][0]).toMatchObject({
      deliveryId,
      userId,
      title: 'Tiêu đề',
      // notificationId: app cần nó để đánh dấu đúng dòng đã đọc khi người dùng bấm vào thông báo hệ thống
      data: { groupId: 'g1', notificationId },
      targets: [`tok-${userId}`]
    });
  });

  it('quá hạn → EXPIRED, không gọi adapter, không tính là lỗi (QĐ-6)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), expiresInMs: -1000 });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'EXPIRED', last_error: null });
    expect(adapter.calls).toHaveLength(0);
  });

  it('đã đọc rồi → SKIPPED, không gọi adapter (QĐ-13)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), readAt: new Date() });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SKIPPED', last_error: null });
    expect(adapter.calls).toHaveLength(0);
  });

  it('token chết → xoá token khỏi device_tokens, delivery FAILED, không thử lại (QĐ-5)', async () => {
    const userId = await seedUser(ds);
    const deadToken = `tok-dead-${userId}`;
    await seedToken(ds, userId, deadToken);
    const { deliveryId } = await seedDelivery(ds, { userId });
    adapter.decide = () => ({
      outcome: 'PERMANENT',
      error: 'messaging/registration-token-not-registered',
      deadTargets: [deadToken]
    });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      last_error: 'messaging/registration-token-not-registered'
    });
    const tokens = await ds.query<unknown[]>(`SELECT 1 FROM device_tokens WHERE token = $1`, [deadToken]);
    expect(tokens).toHaveLength(0);
  });

  it('lỗi vĩnh viễn → FAILED kèm mã lỗi, ghi log ERROR', async () => {
    const errorLog = jest.spyOn(dispatcher['logger'], 'error').mockImplementation();
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => ({ outcome: 'PERMANENT', error: 'messaging/invalid-payload' });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      last_error: 'messaging/invalid-payload'
    });
    expect(errorLog).toHaveBeenCalledWith(expect.stringContaining('messaging/invalid-payload'));
  });

  it('người nhận chưa có token (NO_TOKEN) → FAILED nhưng KHÔNG ghi log ERROR — không phải lỗi (spec Mục 5.4)', async () => {
    const errorLog = jest.spyOn(dispatcher['logger'], 'error').mockImplementation();
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => ({ outcome: 'PERMANENT', error: 'NO_TOKEN' });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'FAILED', last_error: 'NO_TOKEN' });
    expect(errorLog).not.toHaveBeenCalled();
  });

  it('lỗi thoáng qua lần 1 → vẫn PENDING, mốc thử lại lùi ~30 giây, drain kế tiếp chưa nhận lại', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => ({ outcome: 'TRANSIENT', error: 'messaging/server-unavailable' });

    await dispatcher.drain();
    await dispatcher.drain();

    const row = await getDelivery(ds, deliveryId);
    expect(row).toMatchObject({ status: 'PENDING', attempts: 1 });
    // So đồng hồ của DB (có thể ở xa, vd Neon) với đồng hồ máy chạy test nên cần dung sai: cận trên vẫn
    // phân biệt được mốc 30 giây với mốc kế tiếp 120 giây.
    const waitMs = row.next_attempt_at.getTime() - Date.now();
    expect(waitMs).toBeGreaterThan(20_000);
    expect(waitMs).toBeLessThan(40_000);
    expect(adapter.calls).toHaveLength(1);
  });

  it('lỗi thoáng qua ở lần thứ 5 → FAILED: không còn lần 6 để mốc kế tiếp trỏ tới', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), attempts: 4 });
    adapter.decide = () => ({ outcome: 'TRANSIENT', error: 'messaging/server-unavailable' });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      attempts: 5,
      last_error: 'messaging/server-unavailable'
    });
  });

  it('dòng đã thử 5 lần mà tiến trình chết trước khi ghi kết quả → FAILED MAX_ATTEMPTS, không crash câu nhận việc', async () => {
    // attempts = 5 vẫn PENDING: lần nhận kế tiếp là lần 6, mà BACKOFF_SECONDS[5] là NULL.
    // Thiếu COALESCE thì next_attempt_at = NULL, vi phạm NOT NULL và MỌI lượt drain đều hỏng từ đó.
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), attempts: 5 });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'FAILED', last_error: 'MAX_ATTEMPTS' });
    expect(adapter.calls).toHaveLength(0);
  });

  it('nhận việc xong mà tiến trình chết → dòng vẫn PENDING, mốc đã lùi, tự được nhận lại đúng mốc (QĐ-15)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher['claim'](); // "tiến trình chết" ngay sau câu nhận việc, trước khi gọi adapter

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 1 });
    await dispatcher.drain();
    expect(adapter.calls).toHaveLength(0); // mốc chưa tới → chưa ai lấy lại

    await ds.query(`UPDATE notification_deliveries SET next_attempt_at = now() - interval '1 second' WHERE id = $1`, [
      deliveryId
    ]);
    await dispatcher.drain();
    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SENT', attempts: 2 });
  });

  it('admin tắt kênh → dòng của kênh đó không được nhận', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    await ds.query(`UPDATE notification_channels SET enabled = false WHERE key = 'PUSH'`);
    try {
      await dispatcher.drain();
    } finally {
      await ds.query(`UPDATE notification_channels SET enabled = true WHERE key = 'PUSH'`);
    }

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 0 });
    expect(adapter.calls).toHaveLength(0);
  });

  it('adapter chưa sẵn sàng (thiếu credential Firebase) → FAILED PUSH_ADAPTER_UNAVAILABLE (QĐ-11)', async () => {
    adapter.ready = false;
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      last_error: 'PUSH_ADAPTER_UNAVAILABLE'
    });
    expect(adapter.calls).toHaveLength(0);
  });

  it('adapter ném lỗi đồng bộ → coi là thoáng qua, drain không ném ra ngoài', async () => {
    jest.spyOn(dispatcher['logger'], 'error').mockImplementation();
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => {
      throw new Error('bug trong adapter');
    };

    await expect(dispatcher.drain()).resolves.toBeUndefined();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 1 });
  });

  it('lỗi ở bước nhận việc → drain không ném, cờ isDraining được nhả, lượt sau vẫn chạy', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    jest
      .spyOn(dispatcher as unknown as { claim: () => Promise<unknown> }, 'claim')
      .mockRejectedValueOnce(new Error('db down'));
    jest.spyOn(dispatcher['logger'], 'error').mockImplementation();

    await expect(dispatcher.drain()).resolves.toBeUndefined();
    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SENT' });
  });

  it('hai drain chạy chồng nhau → mỗi delivery được gửi đúng MỘT lần', async () => {
    for (let i = 0; i < 3; i++) await seedDelivery(ds, { userId: await seedUser(ds) });

    await Promise.all([dispatcher.drain(), dispatcher.drain()]);

    expect(adapter.sentItemCount).toBe(3);
  });

  it('gom các delivery cùng kênh vào MỘT lần gọi adapter', async () => {
    for (let i = 0; i < 3; i++) await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher.drain();

    expect(adapter.calls).toHaveLength(1);
    expect(adapter.calls[0]).toHaveLength(3);
  });

  it('tick() nuốt mọi lỗi — lớp 4 của spec Mục 7.2', async () => {
    jest.spyOn(dispatcher, 'drain').mockRejectedValueOnce(new Error('bất ngờ'));
    jest.spyOn(dispatcher['logger'], 'error').mockImplementation();

    await expect(dispatcher.tick()).resolves.toBeUndefined();
  });

  it('một mẻ 500 delivery tốn một số câu lệnh SQL cố định, không tỉ lệ với 500 (QĐ-16)', async () => {
    const pattern = await seedBulkDeliveries(ds, 500);
    const querySpy = jest.spyOn(PostgresQueryRunner.prototype, 'query');

    await dispatcher.drain();

    // nhận việc + nạp token + ghi SENT + lần nhận việc cuối (rỗng) = 4
    expect(querySpy.mock.calls.length).toBeLessThanOrEqual(6);
    expect(adapter.sentItemCount).toBe(500);
    const [{ sent }] = await ds.query<{ sent: string }[]>(
      `SELECT count(*) AS sent FROM notification_deliveries d
       JOIN notifications n ON n.id = d.notification_id JOIN users u ON u.id = n.user_id
       WHERE d.status = 'SENT' AND u.email LIKE $1`,
      [pattern]
    );
    expect(sent).toBe('500');
  });
});
