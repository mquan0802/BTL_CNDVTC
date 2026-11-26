import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { createIntegrationModule, membershipOf, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { SyncService } from './sync.service';

describe('SyncService.getChanges (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let settlements: SettlementsService;
  let sync: SyncService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [SyncService] });
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    settlements = moduleRef.get(SettlementsService);
    sync = moduleRef.get(SyncService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  async function setup(expenseCount: number) {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.userIds.map((userId, i) => ({ userId, memberId: g.memberIds[i] }));
    const ids: string[] = [];
    for (let i = 0; i < expenseCount; i++) {
      const e = await seedExpense(expenses, {
        groupId: g.groupId,
        payerUserId: a.userId,
        payerMemberId: a.memberId,
        participantMemberIds: g.memberIds,
        amount: '10000'
      });
      ids.push(e.id);
    }
    return { groupId: g.groupId, a, b, ids };
  }

  it('since = 0 trả đủ khoản chi (kèm phần chia), kể cả khoản đã xóa, và thanh toán', async () => {
    const ctx = await setup(2);
    await expenses.deleteExpense(ctx.ids[1], ctx.a.userId);
    const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
    const s = await settlements.createManual(bMembership, { toMemberId: ctx.a.memberId, amount: '5000' });

    const result = await sync.getChanges(ctx.groupId, 0, 200);

    expect(result.hasMore).toBe(false);
    const byId = new Map(result.expenses.map((e) => [e.id, e]));
    expect(byId.get(ctx.ids[1])?.status).toBe('DELETED');
    expect(byId.get(ctx.ids[0])?.shares).toHaveLength(2);
    expect(byId.get(ctx.ids[0])?.shares[0].amount).toBe('5000');
    expect(result.settlements.map((x) => x.id)).toEqual([s.id]);
    const [{ revision }] = await ds.query<{ revision: string }[]>(`SELECT revision FROM groups WHERE id = $1`, [
      ctx.groupId
    ]);
    expect(result.revision).toBe(Number(revision));
  });

  it('khoản chi kèm version, splitType, receiptUrl, updatedAt để máy sửa được khi ngoại tuyến (G3-8)', async () => {
    const ctx = await setup(1);
    await expenses.updateExpense(ctx.ids[0], ctx.a.userId, { version: 1, title: 'Mới' });

    const [e] = (await sync.getChanges(ctx.groupId, 0, 200)).expenses;

    expect(e).toMatchObject({ version: 2, splitType: 'EQUAL', receiptUrl: null, categoryId: null });
    expect(new Date(e.updatedAt).toISOString()).toBe(e.updatedAt);
  });

  it('lần sau chỉ trả phần thay đổi kể từ revision đã lưu', async () => {
    const ctx = await setup(2);
    const first = await sync.getChanges(ctx.groupId, 0, 200);

    await expenses.updateExpense(ctx.ids[0], ctx.a.userId, { version: 1, title: 'Mới' });
    const second = await sync.getChanges(ctx.groupId, first.revision, 200);

    expect(second.expenses.map((e) => e.id)).toEqual([ctx.ids[0]]);
    expect(second.expenses[0].title).toBe('Mới');
    expect(second.settlements).toEqual([]);
  });

  it('không có gì mới → mảng rỗng, revision giữ nguyên', async () => {
    const ctx = await setup(1);
    const first = await sync.getChanges(ctx.groupId, 0, 200);
    const again = await sync.getChanges(ctx.groupId, first.revision, 200);
    expect(again).toEqual({ expenses: [], settlements: [], revision: first.revision, hasMore: false });
  });

  it('limit nhỏ → phân trang qua hasMore, ghép lại không thiếu không trùng', async () => {
    const ctx = await setup(5);
    const seen: string[] = [];
    let since = 0;
    let pages = 0;
    for (;;) {
      const page = await sync.getChanges(ctx.groupId, since, 2);
      seen.push(...page.expenses.map((e) => e.id));
      since = page.revision;
      pages++;
      if (!page.hasMore) break;
    }
    expect(pages).toBe(3);
    expect(seen.sort()).toEqual([...ctx.ids].sort());
  });

  it('thanh toán hoàn tất với số thực nhận: amount gửi xuống máy là số được tính vào số dư (QĐ-G)', async () => {
    const ctx = await setup(1); // A trả 10.000 chia đôi → B nợ A 5.000
    const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
    const s = await settlements.createSelfPay(bMembership, { toMemberId: ctx.a.memberId, amount: '5000' });
    await settlements.completeSettlement(s.id, '3000', ctx.a.userId, 'BANK_NOTIFICATION');

    const result = await sync.getChanges(ctx.groupId, 0, 200);

    expect(result.settlements.find((x) => x.id === s.id)?.amount).toBe('3000');
  });
});
