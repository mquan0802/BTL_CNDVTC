import { TestingModule } from '@nestjs/testing';
import { DataSource, Repository } from 'typeorm';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { createIntegrationModule, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { ExpenseSearchService } from './expense-search.service';

describe('ExpenseSearchService — kiểm thử tích hợp (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let search: ExpenseSearchService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [ExpenseSearchService] });
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    search = moduleRef.get(ExpenseSearchService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  it('hạ tầng: extension unaccent đã bật', async () => {
    const [{ installed }] = await ds.query<{ installed: boolean }[]>(
      `SELECT EXISTS(SELECT 1 FROM pg_extension WHERE extname = 'unaccent') AS installed`
    );
    expect(installed).toBe(true);
  });

  it('kết hợp nhiều điều kiện lọc cùng lúc', async () => {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.memberIds;
    const target = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a, b],
      amount: '100000'
    });
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[1],
      payerMemberId: b,
      participantMemberIds: [a, b],
      amount: '50000'
    });

    const result = await search.search(g.groupId, { paidByMemberIds: [a] }, { limit: 20 });

    expect(result.items.map((i) => i.id)).toEqual([target.id]);
  });

  it('totalAmount bằng tổng BigInt của toàn bộ tập kết quả, không phải tổng trang hiện tại', async () => {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.memberIds;
    for (const amount of ['10000', '20000', '30000']) {
      await seedExpense(expenses, {
        groupId: g.groupId,
        payerUserId: g.userIds[0],
        payerMemberId: a,
        participantMemberIds: [a, b],
        amount
      });
    }

    const result = await search.search(g.groupId, {}, { limit: 1 });

    expect(result.items).toHaveLength(1);
    expect(result.totalAmount).toBe('60000');
    expect(result.totalCount).toBe(3);
  });

  it('thêm khoản chi mới giữa lúc phân trang không lặp và không sót bản ghi', async () => {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.memberIds;
    for (let i = 0; i < 3; i++) {
      await seedExpense(expenses, {
        groupId: g.groupId,
        payerUserId: g.userIds[0],
        payerMemberId: a,
        participantMemberIds: [a, b],
        amount: '1000'
      });
    }

    const page1 = await search.search(g.groupId, {}, { limit: 2 });
    expect(page1.items).toHaveLength(2);
    expect(page1.nextCursor).not.toBeNull();

    // Khoản chi mới chèn ngay trước trang 1 (spentAt mới hơn mọi khoản đã có).
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a, b],
      amount: '1000'
    });

    const page2 = await search.search(g.groupId, {}, { limit: 2, cursor: page1.nextCursor });
    const allIds = [...page1.items, ...page2.items].map((i) => i.id);
    expect(new Set(allIds).size).toBe(allIds.length);
    expect(page2.items.map((i) => i.id)).not.toEqual(expect.arrayContaining(page1.items.map((i) => i.id)));
  });

  it('hai khoản chi cùng spentAt không làm con trỏ nhảy cóc', async () => {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.memberIds;
    const sameSpentAt = new Date().toISOString();
    const expenseRepo: Repository<ExpenseEntity> = ds.getRepository(ExpenseEntity);

    const first = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a, b],
      amount: '1000'
    });
    const second = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a, b],
      amount: '1000'
    });
    await expenseRepo.update({ id: first.id }, { spentAt: new Date(sameSpentAt) });
    await expenseRepo.update({ id: second.id }, { spentAt: new Date(sameSpentAt) });

    const page1 = await search.search(g.groupId, {}, { limit: 1 });
    const page2 = await search.search(g.groupId, {}, { limit: 1, cursor: page1.nextCursor });

    expect(page1.items[0].id).not.toBe(page2.items[0].id);
  });

  it('tìm từ khóa không dấu khớp được tiêu đề có dấu', async () => {
    const g = await seedGroup(ds, 1);
    const [a] = g.memberIds;
    const expenseRepo: Repository<ExpenseEntity> = ds.getRepository(ExpenseEntity);
    const created = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a],
      amount: '1000'
    });
    await expenseRepo.update({ id: created.id }, { title: 'Ăn trưa ở Đà Lạt' });

    const result = await search.search(g.groupId, { q: 'da lat' }, { limit: 20 });

    expect(result.items.map((i) => i.id)).toContain(created.id);
  });

  it('gõ ký tự % trong từ khóa không bị hiểu thành wildcard khớp mọi dòng', async () => {
    const g = await seedGroup(ds, 1);
    const [a] = g.memberIds;
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: a,
      participantMemberIds: [a],
      amount: '1000'
    });

    const result = await search.search(g.groupId, { q: '50%' }, { limit: 20 });

    expect(result.items).toHaveLength(0);
  });

  it('nhóm 500 khoản chi: phản hồi dưới 500ms ở phân vị 95', async () => {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.memberIds;
    for (let i = 0; i < 500; i++) {
      await seedExpense(expenses, {
        groupId: g.groupId,
        payerUserId: g.userIds[0],
        payerMemberId: a,
        participantMemberIds: [a, b],
        amount: '1000'
      });
    }

    const durations: number[] = [];
    for (let i = 0; i < 20; i++) {
      const start = Date.now();
      await search.search(g.groupId, { statuses: ['ACTIVE'] }, { limit: 20 });
      durations.push(Date.now() - start);
    }
    durations.sort((x, y) => x - y);
    const p95 = durations[Math.floor(durations.length * 0.95)];

    expect(p95).toBeLessThan(500);
  }, 60000);
});
