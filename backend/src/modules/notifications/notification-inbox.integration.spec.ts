import { NotFoundException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { NotificationInboxService } from './notification-inbox.service';

describe('NotificationInboxService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let inbox: NotificationInboxService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [NotificationInboxService] });
    ds = moduleRef.get(DataSource);
    inbox = moduleRef.get(NotificationInboxService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  /** n thông báo, cách nhau 1 giây, cái i có tiêu đề `tin-i` (i càng lớn càng mới). Một câu lệnh. */
  async function seedInbox(userId: string, n: number): Promise<string[]> {
    const base = Date.now() - n * 1000;
    const rows = await ds.query<{ id: string }[]>(
      `INSERT INTO notifications (user_id, type, title, body, expires_at, created_at)
       SELECT $1, 'EXPENSE_CREATED', 'tin-' || i, 'b', now() + interval '1 hour',
              to_timestamp(($2::bigint + i * 1000) / 1000.0)
       FROM generate_series(0, $3::int - 1) AS i
       RETURNING id`,
      [userId, base, n]
    );
    return rows.map((row) => row.id);
  }

  it('phân trang theo con trỏ: không trùng, không sót, mới nhất trước', async () => {
    const userId = await seedUser(ds);
    await seedInbox(userId, 5);

    const page1 = await inbox.list(userId, 2);
    const page2 = await inbox.list(userId, 2, page1.nextCursor);
    const page3 = await inbox.list(userId, 2, page2.nextCursor);

    expect([...page1.items, ...page2.items, ...page3.items].map((n) => n.title)).toEqual([
      'tin-4',
      'tin-3',
      'tin-2',
      'tin-1',
      'tin-0'
    ]);
    expect(page1.nextCursor).not.toBeNull();
    expect(page3.nextCursor).toBeNull();
  });

  it('chỉ thấy thông báo của chính mình', async () => {
    const [a, b] = [await seedUser(ds), await seedUser(ds)];
    await seedInbox(a, 2);

    expect((await inbox.list(b, 10)).items).toHaveLength(0);
  });

  it('trả đủ trường cho client: readAt null khi chưa đọc, data là object', async () => {
    const userId = await seedUser(ds);
    await seedInbox(userId, 1);

    const [item] = (await inbox.list(userId, 10)).items;

    expect(item).toMatchObject({ type: 'EXPENSE_CREATED', body: 'b', readAt: null, data: {} });
    expect(typeof item.createdAt).toBe('string');
  });

  it('unread-count chỉ đếm chưa đọc', async () => {
    const userId = await seedUser(ds);
    const ids = await seedInbox(userId, 3);
    await inbox.markRead(userId, ids[0]);

    expect(await inbox.unreadCount(userId)).toBe(2);
  });

  it('markRead đặt read_at; bấm lại không đổi mốc đã đặt (idempotent)', async () => {
    const userId = await seedUser(ds);
    const [id] = await seedInbox(userId, 1);

    await inbox.markRead(userId, id);
    const [first] = await ds.query<{ read_at: Date }[]>(`SELECT read_at FROM notifications WHERE id = $1`, [id]);
    await inbox.markRead(userId, id);
    const [second] = await ds.query<{ read_at: Date }[]>(`SELECT read_at FROM notifications WHERE id = $1`, [id]);

    expect(first.read_at).toBeInstanceOf(Date);
    expect(second.read_at.getTime()).toBe(first.read_at.getTime());
  });

  it('markRead thông báo của người khác → 404 (không lộ là có tồn tại)', async () => {
    const [owner, other] = [await seedUser(ds), await seedUser(ds)];
    const [id] = await seedInbox(owner, 1);

    await expect(inbox.markRead(other, id)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('markAllRead đánh dấu mọi dòng chưa đọc của mình và trả số dòng đổi; không đụng người khác', async () => {
    const [a, b] = [await seedUser(ds), await seedUser(ds)];
    await seedInbox(a, 3);
    await seedInbox(b, 2);

    expect(await inbox.markAllRead(a)).toBe(3);
    expect(await inbox.unreadCount(a)).toBe(0);
    expect(await inbox.unreadCount(b)).toBe(2);
    expect(await inbox.markAllRead(a)).toBe(0);
  });
});
