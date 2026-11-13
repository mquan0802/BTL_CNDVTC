import { Injectable, Logger } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { PostgresQueryRunner } from 'typeorm/driver/postgres/PostgresQueryRunner';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { EnqueueInput, NotificationsService } from './notifications.service';

const input = (userId: string, over: Partial<EnqueueInput> = {}): EnqueueInput => ({
  type: 'EXPENSE_CREATED',
  recipientIds: [userId],
  title: 'Khoản chi mới',
  body: 'Ăn trưa · 90.000đ',
  data: { groupId: 'g1' },
  ...over
});

/** Ba cách gọi notifyAfterCommit: trong transaction (commit), trong transaction (rollback), và không có transaction. */
@Injectable()
class Fixture {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly ds: DataSource
  ) {}

  @Transactional()
  async commitThen(userId: string): Promise<void> {
    await this.ds.query('SELECT 1');
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
  }

  @Transactional()
  async rollbackThen(userId: string): Promise<void> {
    await this.ds.query('SELECT 1');
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
    throw new Error('nghiệp vụ hỏng');
  }

  withoutTransaction(userId: string): void {
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
  }
}

describe('NotificationsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let notifications: NotificationsService;
  let fixture: Fixture;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [Fixture] });
    ds = moduleRef.get(DataSource);
    notifications = moduleRef.get(NotificationsService);
    fixture = moduleRef.get(Fixture);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const inboxOf = (userId: string) => ds.query(`SELECT id, type FROM notifications WHERE user_id = $1`, [userId]);
  const deliveriesOf = (userId: string) =>
    ds.query(
      `SELECT d.status, d.channel_key FROM notification_deliveries d
       JOIN notifications n ON n.id = d.notification_id WHERE n.user_id = $1`,
      [userId]
    );

  describe('enqueue', () => {
    it('ghi hộp thư cho mọi người nhận và delivery PENDING cho người bật PUSH', async () => {
      const [a, b] = [await seedUser(ds), await seedUser(ds)];

      const result = await notifications.enqueue(input(a, { recipientIds: [a, b] }));

      expect(result).toEqual({ inbox: 2, push: 2 });
      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(b)).toEqual([{ status: 'PENDING', channel_key: 'PUSH' }]);
    });

    it('người nhận trùng lặp chỉ được tính một lần', async () => {
      const a = await seedUser(ds);

      const result = await notifications.enqueue(input(a, { recipientIds: [a, a, a] }));

      expect(result.inbox).toBe(1);
    });

    it('người đã tắt PUSH cho loại đó: VẪN có hộp thư, KHÔNG có delivery (QĐ-8)', async () => {
      const a = await seedUser(ds);
      await ds.query(
        `INSERT INTO notification_preferences (user_id, channel_key, type, enabled) VALUES ($1, 'PUSH', 'EXPENSE_CREATED', false)`,
        [a]
      );

      const result = await notifications.enqueue(input(a));

      expect(result).toEqual({ inbox: 1, push: 0 });
      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(a)).toHaveLength(0);
    });

    it('DEBT_REMINDER bắt buộc: dòng cài đặt enabled=false vẫn không tắt được (lớp thứ hai của luật)', async () => {
      const a = await seedUser(ds);
      await ds.query(
        `INSERT INTO notification_preferences (user_id, channel_key, type, enabled) VALUES ($1, 'PUSH', 'DEBT_REMINDER', false)`,
        [a]
      );

      const result = await notifications.enqueue(input(a, { type: 'DEBT_REMINDER' }));

      expect(result.push).toBe(1);
    });

    it('admin tắt kênh → không sinh delivery cho kênh đó', async () => {
      const a = await seedUser(ds);
      await ds.query(`UPDATE notification_channels SET enabled = false WHERE key = 'PUSH'`);
      try {
        await notifications.enqueue(input(a));
      } finally {
        await ds.query(`UPDATE notification_channels SET enabled = true WHERE key = 'PUSH'`);
      }

      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(a)).toHaveLength(0);
    });

    it('hạn dùng tính theo loại: SYSTEM_ANNOUNCEMENT 7 ngày', async () => {
      const a = await seedUser(ds);
      await notifications.enqueue(input(a, { type: 'SYSTEM_ANNOUNCEMENT' }));

      const [{ days }] = await ds.query<{ days: number }[]>(
        `SELECT round(extract(epoch FROM (expires_at - created_at)) / 86400)::int AS days FROM notifications WHERE user_id = $1`,
        [a]
      );
      expect(days).toBe(7);
    });

    it('1.000 người nhận chỉ tốn một số ít câu lệnh SQL, không tỉ lệ với 1.000 (QĐ-16)', async () => {
      const ids = (
        await ds.query<{ id: string }[]>(
          `INSERT INTO users (email, username)
           SELECT 'q16-' || gen_random_uuid() || '@test.local', 'q' FROM generate_series(1, 1000) RETURNING id`
        )
      ).map((row) => row.id);
      const querySpy = jest.spyOn(PostgresQueryRunner.prototype, 'query');

      const result = await notifications.enqueue(input(ids[0], { recipientIds: ids }));

      expect(result).toEqual({ inbox: 1000, push: 1000 });
      // repo.save(mảng) sẽ ra ~1.000 câu lệnh. Đúng thì là 2: INSERT nhiều VALUES + INSERT … SELECT.
      expect(querySpy.mock.calls.length).toBeLessThanOrEqual(4);
    });

    it('một mẻ ghi hộp thư hỏng → ghi log, trả 0 cho mẻ đó, không ném', async () => {
      const a = await seedUser(ds);
      jest.spyOn(notifications['notificationRepo'], 'insert').mockRejectedValueOnce(new Error('mẻ hỏng'));
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      await expect(notifications.enqueue(input(a))).resolves.toEqual({ inbox: 0, push: 0 });
      expect(errorLog).toHaveBeenCalled();
    });
  });

  describe('notifyAfterCommit', () => {
    it('trong @Transactional và commit → thông báo được xếp hàng SAU commit (QĐ-2)', async () => {
      const a = await seedUser(ds);

      await fixture.commitThen(a);

      await eventually(async () => expect(await inboxOf(a)).toHaveLength(1));
    });

    it('trong @Transactional và ROLLBACK → không có dòng thông báo nào (QĐ-2)', async () => {
      const a = await seedUser(ds);

      await expect(fixture.rollbackThen(a)).rejects.toThrow('nghiệp vụ hỏng');
      await new Promise((resolve) => setTimeout(resolve, 300)); // đủ để hook sai (nếu có) kịp bắn

      expect(await inboxOf(a)).toHaveLength(0);
    });

    it('gọi từ nơi KHÔNG có @Transactional vẫn chạy, không ném (QĐ-14) — ca của friendships.service', async () => {
      const a = await seedUser(ds);

      expect(() => fixture.withoutTransaction(a)).not.toThrow();

      await eventually(async () => expect(await inboxOf(a)).toHaveLength(1));
    });

    it('thunk reject → chỉ ghi log, không ném ra ngoài', async () => {
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      expect(() => notifications.notifyAfterCommit(() => Promise.reject(new Error('tra cứu hỏng')))).not.toThrow();

      await eventually(() => {
        expect(errorLog).toHaveBeenCalled();
        return Promise.resolve();
      });
    });

    it('thunk ném ĐỒNG BỘ → vẫn không ném ra ngoài (việc dựng nội dung nằm trong vùng được bọc)', async () => {
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      expect(() =>
        notifications.notifyAfterCommit(() => {
          throw new Error('ném đồng bộ');
        })
      ).not.toThrow();

      await eventually(() => {
        expect(errorLog).toHaveBeenCalled();
        return Promise.resolve();
      });
    });

    it('thunk trả mảng rỗng → không ghi gì, không kích dispatcher', async () => {
      const drain = jest.spyOn(notifications['dispatcher'], 'drain');

      notifications.notifyAfterCommit(() => Promise.resolve<EnqueueInput[]>([]));
      await new Promise((resolve) => setTimeout(resolve, 100));

      expect(drain).not.toHaveBeenCalled();
    });
  });

  describe('broadcast', () => {
    const TITLE = '[TEST] Bảo trì';

    beforeAll(async () => {
      // Đảm bảo có hơn một mẻ (mẻ = 1.000) để test "mẻ hỏng thì chạy tiếp" có nghĩa.
      await ds.query(
        `INSERT INTO users (email, username)
         SELECT 'bc-' || gen_random_uuid() || '@test.local', 'b' FROM generate_series(1, 1200)`
      );
    });

    afterAll(async () => {
      await ds.query(`DELETE FROM notifications WHERE type = 'SYSTEM_ANNOUNCEMENT' AND title LIKE '[TEST]%'`);
    });

    const activeUsers = async () =>
      Number((await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM users WHERE status = 'ACTIVE'`))[0].n);

    it('ghi hộp thư cho MỌI người dùng đang hoạt động, gọi onChunk từng mẻ, KHÔNG tạo delivery', async () => {
      const total = await activeUsers();
      const seen: string[] = [];

      const inbox = await notifications.broadcast(TITLE, 'Hệ thống bảo trì lúc 2h sáng', (rows) => {
        seen.push(...rows.map((r) => r.id));
        return Promise.resolve();
      });

      expect(inbox).toBe(total);
      expect(seen).toHaveLength(total);
      const [{ n }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM notification_deliveries d JOIN notifications n ON n.id = d.notification_id
         WHERE n.id = ANY($1::uuid[])`,
        [seen.slice(0, 1000)]
      );
      expect(Number(n)).toBe(0);
    }, 120_000);

    it('một mẻ hỏng → các mẻ còn lại VẪN ghi; onChunk ném lỗi cũng không dừng vòng', async () => {
      const total = await activeUsers();
      jest.spyOn(notifications['notificationRepo'], 'insert').mockRejectedValueOnce(new Error('mẻ đầu hỏng'));
      jest.spyOn(Logger.prototype, 'error').mockImplementation();
      const onChunk = jest.fn().mockRejectedValue(new Error('callback hỏng'));

      const inbox = await notifications.broadcast(TITLE, 'Lần hai', onChunk);

      expect(inbox).toBe(total - 1000);
      expect(onChunk).toHaveBeenCalledTimes(Math.ceil((total - 1000) / 1000));
    }, 120_000);
  });
});
