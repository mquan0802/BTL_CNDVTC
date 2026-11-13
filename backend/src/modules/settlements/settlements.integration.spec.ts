import { Logger } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { generateReferenceCode } from 'src/modules/payments/reference-code';
import { SettlementEntity } from './entities/settlement.entity';
import { SettlementsService } from './settlements.service';
import {
  createIntegrationModule,
  eventually,
  membershipOf,
  seedExpense,
  seedGroup
} from 'src/test-support/integration-module';

describe('Settlements — kiểm thử tích hợp (Postgres thật)', () => {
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

  it('khoản chi LOCKED không sửa được số tiền (QT-05)', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    const version = (await ds.getRepository(ExpenseEntity).findOneByOrFail({ id: ctx.expenseId })).version;

    await expect(
      expenses.updateExpense(ctx.expenseId, ctx.a.userId, { version, amount: '1000' })
    ).rejects.toMatchObject({ errorCode: 'EXPENSE_LOCKED' });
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

  it('một thanh toán = MỘT dòng nhật ký SETTLEMENT_CONFIRMED (kèm số khoản chi bị khoá), ghi SAU commit', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    await eventually(async () => {
      const repo = ds.getRepository(LedgerEntryEntity);
      const confirmed = await repo.find({ where: { targetId: s.id, action: LedgerEntryType.SETTLEMENT_CONFIRMED } });
      expect(confirmed).toHaveLength(1);
      expect(confirmed[0].afterData).toMatchObject({ lockedExpenseCount: 1 });
    });
    // Khoá hàng loạt không để lại dòng nhật ký riêng cho từng khoản chi: chỉ còn dòng lúc tạo.
    const expenseEntries = await ds.getRepository(LedgerEntryEntity).find({ where: { targetId: ctx.expenseId } });
    expect(expenseEntries.map((e) => e.action)).toEqual([LedgerEntryType.EXPENSE_CREATED]);
  });

  it('nhật ký lỗi không làm hỏng nghiệp vụ: confirm vẫn thành công', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    // appendSafe gọi this.append — ép nó lỗi trên đúng instance mà service đang dùng.
    jest.spyOn(moduleRef.get(LedgerService), 'append').mockRejectedValue(new Error('ledger down'));

    await expect(settlements.confirm(s.id, ctx.a.userId)).resolves.toMatchObject({ status: 'COMPLETED' });
    expect(await statusOf(ctx.expenseId)).toBe('LOCKED');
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

  it('QT-18 ở tầng DB: index phủ cả AWAITING_CONFIRMATION, dòng đã đóng thì không chặn', async () => {
    const ctx = await setupGroup();
    const insert = (status: string) =>
      ds.query(
        `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
         VALUES ($1, $2, $3, 1000, 'MANUAL', $4, $2)`,
        [ctx.groupId, ctx.b.memberId, ctx.a.memberId, status]
      );

    await insert('CANCELLED');
    await insert('AWAITING_CONFIRMATION');
    await expect(insert('AWAITING_CONFIRMATION')).rejects.toMatchObject({ driverError: { code: '23505' } });
    await expect(insert('PENDING')).rejects.toMatchObject({ driverError: { code: '23505' } });
  });

  describe('QT-18: PENDING bỏ dở của người kia (mở QR rồi không chuyển) không khóa cặp mãi', () => {
    /** B mở QR trả A (PENDING B → A), rồi B chi 300.000 chia ba → nợ đảo: A nợ B 40.000. */
    async function bOpenedQrThenDebtFlipped(intentExpiresAt: string | null) {
      const ctx = await setupGroup();
      const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
      const stale = await settlements.createSelfPay(bMembership, { toMemberId: ctx.a.memberId, amount: '30000' });
      if (intentExpiresAt) {
        await ds.query(
          `INSERT INTO payment_intents (settlement_id, ref_code, qr_payload, expires_at)
           VALUES ($1, $2, 'qr-test', now() + $3::interval)`,
          [stale.id, generateReferenceCode(), intentExpiresAt]
        );
      }
      await seedExpense(expenses, {
        groupId: ctx.groupId,
        payerUserId: ctx.b.userId,
        payerMemberId: ctx.b.memberId,
        participantMemberIds: [ctx.a.memberId, ctx.b.memberId, ctx.c.memberId],
        amount: '300000'
      });
      const aMembership = await membershipOf(ds, ctx.groupId, ctx.a.userId);
      return {
        ctx,
        stale,
        aPaysB: () => settlements.createSelfPay(aMembership, { toMemberId: ctx.b.memberId, amount: '40000' })
      };
    }

    const statusOfSettlement = async (id: string) =>
      (await ds.getRepository(SettlementEntity).findOneByOrFail({ id })).status;

    it('mã QR đã hết hạn → hủy dòng cũ, người kia tạo được thanh toán chiều mới', async () => {
      const { stale, aPaysB } = await bOpenedQrThenDebtFlipped('-1 minute');

      await expect(aPaysB()).resolves.toMatchObject({ status: 'PENDING' });
      expect(await statusOfSettlement(stale.id)).toBe('CANCELLED');
    });

    it('chưa từng sinh mã QR → cũng hủy được', async () => {
      const { stale, aPaysB } = await bOpenedQrThenDebtFlipped(null);

      await expect(aPaysB()).resolves.toMatchObject({ status: 'PENDING' });
      expect(await statusOfSettlement(stale.id)).toBe('CANCELLED');
    });

    it('mã QR còn hạn (người kia có thể đang chuyển) → chặn, báo số phút còn lại, dòng cũ giữ nguyên', async () => {
      const { stale, aPaysB } = await bOpenedQrThenDebtFlipped('10 minutes');

      await expect(aPaysB()).rejects.toMatchObject({
        errorCode: 'PAYMENT_QR_ACTIVE',
        details: { retryAfterMinutes: 10 }
      });
      expect(await statusOfSettlement(stale.id)).toBe('PENDING');
    });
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

  it('hoàn tất với số thực nhận: amount giữ nguyên, actual_amount ghi số thật, số dư tính theo số thật (QĐ-G)', async () => {
    const ctx = await setupGroup();
    const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
    const s = await settlements.createSelfPay(bMembership, { toMemberId: ctx.a.memberId, amount: '30000' });

    await settlements.completeSettlement(s.id, '20000', ctx.a.userId, 'BANK_NOTIFICATION');

    const row = await ds.getRepository(SettlementEntity).findOneByOrFail({ id: s.id });
    expect(row.amount).toBe('30000');
    expect(row.actualAmount).toBe('20000');
    const balances = await moduleRef.get(BalancesService).getBalances(ctx.groupId);
    expect(balances[ctx.b.memberId]).toBe('-10000');
    expect(balances[ctx.a.memberId]).toBe('40000');
  });

  it('số dư cả nhóm: bỏ khoản chi DELETED, thanh toán chưa hoàn tất và thành viên nhóm khác', async () => {
    const ctx = await setupGroup(); // A trả 90.000 chia 3 → A +60.000, B −30.000, C −30.000
    const deleted = await seedExpense(expenses, {
      groupId: ctx.groupId,
      payerUserId: ctx.c.userId,
      payerMemberId: ctx.c.memberId,
      participantMemberIds: [ctx.a.memberId, ctx.c.memberId],
      amount: '50000'
    });
    await ds.getRepository(ExpenseEntity).update(deleted.id, { status: 'DELETED' });
    await bPaysA(ctx); // AWAITING_CONFIRMATION — chưa tính
    const [d] = (await seedGroup(ds, 1)).memberIds; // thành viên nhóm khác — không lọt vào

    const balances = await moduleRef.get(BalancesService).getBalances(ctx.groupId);
    expect(balances).toEqual({ [ctx.a.memberId]: '60000', [ctx.b.memberId]: '-30000', [ctx.c.memberId]: '-30000' });
    expect(d in balances).toBe(false);
  });

  it('xác nhận thủ công để actual_amount NULL, số dư tính theo amount', async () => {
    const ctx = await setupGroup();
    const s = await bPaysA(ctx);
    await settlements.confirm(s.id, ctx.a.userId);

    const row = await ds.getRepository(SettlementEntity).findOneByOrFail({ id: s.id });
    expect(row.actualAmount).toBeNull();
    const balances = await moduleRef.get(BalancesService).getBalances(ctx.groupId);
    expect(balances[ctx.b.memberId]).toBe('0');
  });
});
