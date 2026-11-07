import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { FeedbackService } from './feedback.service';

/**
 * DB dùng chung (Neon) có thể đã có phản hồi thật. Dữ liệu test đặt `created_at` ở năm 2999 để luôn
 * đứng đầu danh sách mới-nhất-trước; dữ liệu thật không thể ở tương lai, nên mốc này cũng là cách dọn
 * an toàn phần còn sót của lần chạy trước bị ngắt giữa chừng.
 */
const FUTURE = Date.UTC(2999, 0, 1);

describe('FeedbackService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: FeedbackService;
  let userId: string;

  const clean = () => ds.query(`DELETE FROM feedbacks WHERE created_at >= '2900-01-01' OR user_id = $1`, [userId]);

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [FeedbackService] });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(FeedbackService);
    userId = await seedUser(ds);
    await clean();

    // fb-i càng lớn càng mới. Mới nhất trước: fb-4, fb-3, fb-2, fb-1, fb-0.
    const rows: [number, string[]][] = [
      [1, ['BUG']],
      [5, ['PRAISE']],
      [1, ['BUG', 'SLOW']],
      [2, ['SLOW']],
      [1, []]
    ];
    for (const [i, [rating, tags]] of rows.entries()) {
      await ds.query(`INSERT INTO feedbacks (user_id, rating, tags, message, created_at) VALUES ($1, $2, $3, $4, $5)`, [
        userId,
        rating,
        tags,
        `fb-${i}`,
        new Date(FUTURE + i * 1000)
      ]);
    }
  });

  afterAll(async () => {
    await clean();
    await moduleRef.close();
  });

  const messages = (items: { message: string | null }[], n: number) => items.slice(0, n).map((f) => f.message);

  it('không lọc: phân trang theo cursor, mới nhất trước, không trùng không sót', async () => {
    const p1 = await service.list({ limit: 2 });
    const p2 = await service.list({ limit: 2, cursor: p1.nextCursor ?? undefined });
    const p3 = await service.list({ limit: 1, cursor: p2.nextCursor ?? undefined });

    expect([...p1.items, ...p2.items, ...p3.items].map((f) => f.message)).toEqual([
      'fb-4',
      'fb-3',
      'fb-2',
      'fb-1',
      'fb-0'
    ]);
    expect(p1.nextCursor).not.toBeNull();
  });

  it('lọc theo sao', async () => {
    expect(messages((await service.list({ rating: 1, limit: 10 })).items, 3)).toEqual(['fb-4', 'fb-2', 'fb-0']);
  });

  it('lọc theo nhãn', async () => {
    expect(messages((await service.list({ tag: 'SLOW', limit: 10 })).items, 2)).toEqual(['fb-3', 'fb-2']);
  });

  it('lọc kết hợp sao và nhãn, cursor giữ nguyên bộ lọc', async () => {
    const p1 = await service.list({ rating: 1, tag: 'BUG', limit: 1 });
    const p2 = await service.list({ rating: 1, tag: 'BUG', limit: 1, cursor: p1.nextCursor ?? undefined });

    expect([...p1.items, ...p2.items].map((f) => f.message)).toEqual(['fb-2', 'fb-0']);
  });

  it('mỗi phản hồi kèm người gửi', async () => {
    const [first] = (await service.list({ limit: 1 })).items;

    expect(first.user).toEqual({ id: userId, username: 'u', email: expect.stringMatching(/@test\.local$/) as string });
    expect(first.tags).toEqual([]);
    expect(first.rating).toBe(1);
  });

  it('create lưu xuống DB và trả về kèm người gửi', async () => {
    const created = await service.create(userId, { rating: 4, tags: ['FEATURE_REQUEST'], message: 'Thêm xuất Excel' });

    expect(created).toMatchObject({
      rating: 4,
      tags: ['FEATURE_REQUEST'],
      message: 'Thêm xuất Excel',
      user: { id: userId }
    });
  });

  it('CHECK chặn số sao ngoài 1–5', async () => {
    await expect(ds.query(`INSERT INTO feedbacks (user_id, rating) VALUES ($1, 6)`, [userId])).rejects.toThrow(
      /CHK_feedbacks_rating/
    );
  });
});
