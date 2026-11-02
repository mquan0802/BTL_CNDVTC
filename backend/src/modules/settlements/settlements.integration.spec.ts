import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { SplitTypeDto, UpdateExpenseDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { SettlementEntity } from './entities/settlement.entity';
import { SettlementsService } from './settlements.service';
import { createIntegrationModule, membershipOf, seedExpense, seedGroup } from 'src/test-support/integration-module';

describe('Settlements — kiểm thử tích hợp (Postgres thật)', () => {
  const lockedExpensePatches: [string, Partial<UpdateExpenseDto>][] = [
    ['title', { title: 'Sửa tên' }],
    ['description', { description: 'Sửa mô tả' }],
    ['category', { category: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' }],
    ['receiptUrl', { receiptUrl: 'https://example.com/receipt.png' }],
    ['spentAt', { spentAt: new Date().toISOString() }],
    ['amount', { amount: '1000' }],
    ['paidByMemberId', { paidByMemberId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' }],
    ['split', { split: { kind: SplitTypeDto.EQUAL, participants: ['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'] } }]
  ];

  let moduleRef: TestingModule;
  let ds: DataSource;
  let settlements: SettlementsService;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    settlements = moduleRef.get(SettlementsService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  /** A trả 90.000 chia đều cả ba → A +60.000, B −30.000, C −30.000. */
  async function setupGroup() {
    const g = await seedGroup(ds, 3);
    const [a, b, c] = g.userIds.map((userId, i) => ({ userId, memberId: g.memberIds[i] }));
    const expense = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: a.userId,
      payerMemberId: a.memberId,
      participantMemberIds: g.memberIds,
      amount: '90000'
    });
    return { groupId: g.groupId, a, b, c, expenseId: expense.id };
  }

  /** B báo "đã chuyển" 30.000 cho A, trạng thái AWAITING_CONFIRMATION. */
  async function bPaysA(ctx: Awaited<ReturnType<typeof setupGroup>>) {
    const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
    return settlements.createManual(bMembership, { toMemberId: ctx.a.memberId, amount: '30000' });
  }

  const statusOf = async (expenseId: string) =>
    (await ds.getRepository(ExpenseEntity).findOneByOrFail({ id: expenseId })).status;

  it('hạ tầng: có bảng settlements và index QT-18', async () => {
    const [{ table }] = await ds.query<{ table: string }[]>(
      `SELECT to_regclass('public.settlements')::text AS "table"`
    );
    expect(table).toBe('settlements');
    const rows = await ds.query<unknown[]>(`SELECT 1 FROM pg_indexes WHERE indexname = 'UQ_settlements_pending_pair'`);
    expect(rows).toHaveLength(1);
  });

  it('hoàn tất thanh toán khóa MỌI khoản chi ACTIVE của nhóm và không đụng nhóm khác', async () => {
    const ctx = await setupGroup();
    // Trả bởi C, chia cho A+C — cố ý không đụng số dư của A/B để không đổi
    // mức tối đa mà `bPaysA` (hard-code 30.000) được phép thanh toán bên dưới.
    const second = await seedExpense(expenses, {
      groupId: ctx.groupId,
      payerUserId: ctx.c.userId,
      payerMemberId: ctx.c.memberId,
      participantMemberIds: [ctx.a.memberId, ctx.c.memberId],
      amount: '20000'
    });
    const other = await setupGroup();

    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    expect(await statusOf(ctx.expenseId)).toBe('LOCKED');
    expect(await statusOf(second.id)).toBe('LOCKED');
    expect(await statusOf(other.expenseId)).toBe('ACTIVE');
  });

  it.each(lockedExpensePatches)('khoản chi LOCKED không sửa được trường %s', async (_field, patch) => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    const expenseBefore = await ds.getRepository(ExpenseEntity).findOneByOrFail({ id: ctx.expenseId });
    const ledgerBefore = await ds.getRepository(LedgerEntryEntity).count({ where: { targetId: ctx.expenseId } });

    await expect(
      expenses.updateExpense(ctx.expenseId, ctx.a.userId, { version: expenseBefore.version, ...patch })
    ).rejects.toMatchObject({ errorCode: 'EXPENSE_LOCKED' });

    expect(await ds.getRepository(ExpenseEntity).findOneByOrFail({ id: ctx.expenseId })).toEqual(expenseBefore);
    expect(await ds.getRepository(LedgerEntryEntity).count({ where: { targetId: ctx.expenseId } })).toBe(ledgerBefore);
  });

  it('khoản chi tạo SAU thanh toán vẫn ACTIVE', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    const later = await seedExpense(expenses, {
      groupId: ctx.groupId,
      payerUserId: ctx.c.userId,
      payerMemberId: ctx.c.memberId,
      participantMemberIds: [ctx.a.memberId, ctx.c.memberId],
      amount: '10000'
    });

    expect(await statusOf(later.id)).toBe('ACTIVE');
  });

  it('lỗi giữa chừng thì rollback sạch: settlement giữ nguyên, khoản chi không bị khóa, không có nhật ký xác nhận', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    jest.spyOn(expenses, 'lockAllActiveExpenses').mockRejectedValueOnce(new Error('boom'));

    await expect(settlements.confirm(s.id, ctx.a.userId)).rejects.toThrow('boom');

    const row = await ds.getRepository(SettlementEntity).findOneByOrFail({ id: s.id });
    expect(row.status).toBe('AWAITING_CONFIRMATION');
    expect(row.confirmedAt).toBeNull();
    expect(await statusOf(ctx.expenseId)).toBe('ACTIVE');

    await new Promise((resolve) => setTimeout(resolve, 500));
    const entries = await ds
      .getRepository(LedgerEntryEntity)
      .count({ where: { targetId: s.id, action: LedgerEntryType.SETTLEMENT_CONFIRMED } });
    expect(entries).toBe(0);
  });

  it('nhật ký SETTLEMENT_CONFIRMED và EXPENSE_LOCKED được ghi cùng transaction', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    const repo = ds.getRepository(LedgerEntryEntity);
    expect(await repo.count({ where: { targetId: s.id, action: LedgerEntryType.SETTLEMENT_CONFIRMED } })).toBe(1);
    expect(await repo.count({ where: { targetId: ctx.expenseId, action: LedgerEntryType.EXPENSE_LOCKED } })).toBe(1);
  });

  it('lỗi ghi nhật ký rollback cả nghiệp vụ tài chính', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    jest.spyOn(moduleRef.get(LedgerService), 'append').mockRejectedValue(new Error('ledger down'));

    await expect(settlements.confirm(s.id, ctx.a.userId)).rejects.toThrow('ledger down');
    expect(await statusOf(ctx.expenseId)).toBe('ACTIVE');
    expect(await ds.getRepository(SettlementEntity).findOneByOrFail({ id: s.id })).toMatchObject({
      status: 'AWAITING_CONFIRMATION',
      confirmedAt: null
    });
  });

  it('cơ sở dữ liệu từ chối UPDATE và DELETE nhật ký', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);
    const entry = await ds.getRepository(LedgerEntryEntity).findOneByOrFail({
      targetId: ctx.expenseId,
      action: LedgerEntryType.EXPENSE_LOCKED
    });

    await expect(ds.query(`UPDATE ledger_entries SET action = 'TAMPERED' WHERE id = $1`, [entry.id])).rejects.toThrow(
      'ledger_entries is append-only'
    );
    await expect(ds.query(`DELETE FROM ledger_entries WHERE id = $1`, [entry.id])).rejects.toThrow(
      'ledger_entries is append-only'
    );
    await expect(ds.query(`TRUNCATE ledger_entries`)).rejects.toThrow('ledger_entries is append-only');
  });

  it('QT-18 ở tầng DB: hai dòng PENDING cùng cặp (khác chiều) bị index duy nhất chặn bằng 23505', async () => {
    const ctx = await setupGroup();
    const insert = (payer: string, payee: string) =>
      ds.query(
        `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
         VALUES ($1, $2, $3, 1000, 'MANUAL', 'PENDING', $3)`,
        [ctx.groupId, payer, payee]
      );

    await insert(ctx.b.memberId, ctx.a.memberId);
    await expect(insert(ctx.a.memberId, ctx.b.memberId)).rejects.toMatchObject({ driverError: { code: '23505' } });
  });

  // ponytail: Postgres loopback cục bộ trả lời dưới 1ms nên 2 lệnh confirm() trong cùng
  // 1 process Node vẫn tự nhiên chạy đủ tuần tự để pass dù bỏ `lock: pessimistic_write`
  // ở loadForWrite (đã thử tay, pass 3/3 lần) — ca này không chứng minh được khóa dòng
  // là cần thiết, chỉ xác nhận hành vi đúng khi CÓ khóa. Ép race thật cần độ trễ nhân
  // tạo (xem docs/superpowers/plans/2026-10-02-g1-6-settlements.md, Task 9 Step 3).
  it('hai confirm đồng thời: chỉ một cái thành công, cái kia INVALID_TRANSITION', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);

    const results = await Promise.allSettled([
      settlements.confirm(s.id, ctx.a.userId),
      settlements.confirm(s.id, ctx.a.userId)
    ]);

    const fulfilled = results.filter((r) => r.status === 'fulfilled');
    const rejected = results.filter((r): r is PromiseRejectedResult => r.status === 'rejected');
    expect(fulfilled).toHaveLength(1);
    expect(rejected).toHaveLength(1);
    expect(rejected[0].reason).toMatchObject({ errorCode: 'INVALID_TRANSITION' });
  });
});
