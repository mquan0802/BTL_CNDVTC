import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { SyncService } from 'src/modules/sync/sync.service';
import { createIntegrationModule, eventually, purgeSeeded, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto } from './dto/expense.dto';
import { ExpensesService } from './expenses.service';

describe('Đồng thuận khoản chi — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let balances: BalancesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    balances = moduleRef.get(BalancesService);
  });

  afterAll(async () => {
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  });

  const group = async (n = 3) => {
    const g = await seedGroup(ds, n);
    seeded.groupIds.push(g.groupId);
    seeded.userIds.push(...g.userIds);
    return g;
  };

  const dto = (payer: string, participants: string[], amount = '90000'): CreateExpenseDto =>
    ({
      title: 'Ăn trưa',
      amount,
      paidByMemberId: payer,
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants }
    }) as CreateExpenseDto;

  const revisionOf = async (id: string) =>
    Number((await ds.query<{ revision: string }[]>(`SELECT revision FROM expenses WHERE id = $1`, [id]))[0].revision);

  it('tạo → chờ đồng thuận, số dư không đổi; đủ đồng thuận → ACTIVE, số dư đổi', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    expect(e.status).toBe('PENDING_APPROVAL');
    expect(e.approvals.find((a) => a.memberId === g.memberIds[0])?.decision).toBe('APPROVED');
    expect(Object.values(await balances.getBalances(g.groupId))).toEqual(['0', '0', '0']);

    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    const done = await expenses.decideExpense(e.id, g.userIds[2], 'APPROVED', null);

    expect(done.status).toBe('ACTIVE');
    expect((await balances.getBalances(g.groupId))[g.memberIds[0]]).toBe('60000');
  });

  it('chỉ người tạo vừa trả vừa chịu → ACTIVE ngay', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], [g.memberIds[0]]));
    expect(e.status).toBe('ACTIVE');
  });

  it('ghi hộ người khác trả: người trả cũng phải đồng thuận', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(
      g.groupId,
      g.userIds[0],
      dto(g.memberIds[1], [g.memberIds[0], g.memberIds[2]])
    );
    expect(e.approvals.map((a) => a.memberId).sort()).toEqual([...g.memberIds].sort());
  });

  it('từ chối → REJECTED kèm lý do; người từ chối đổi ý → về PENDING_APPROVAL', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    const rejected = await expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'Tôi không ăn');
    expect(rejected.status).toBe('REJECTED');
    expect(rejected.approvals.find((a) => a.memberId === g.memberIds[1])?.reason).toBe('Tôi không ăn');

    const back = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(back.status).toBe('PENDING_APPROVAL');
    expect(back.approvals.find((a) => a.memberId === g.memberIds[1])?.reason).toBeNull();
  });

  it('người không cần đồng thuận → 403 NOT_APPROVER; khoản đã ACTIVE → 409 EXPENSE_NOT_PENDING', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(
      g.groupId,
      g.userIds[0],
      dto(g.memberIds[0], [g.memberIds[0], g.memberIds[1]])
    );
    await expect(expenses.decideExpense(e.id, g.userIds[2], 'APPROVED', null)).rejects.toMatchObject({
      errorCode: 'NOT_APPROVER'
    });
    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    await expect(expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'muộn')).rejects.toMatchObject({
      errorCode: 'EXPENSE_NOT_PENDING'
    });
  });

  it('đồng thuận không tăng version nhưng tăng revision', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    const before = await revisionOf(e.id);
    const after = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(after.version).toBe(e.version);
    expect(await revisionOf(e.id)).toBeGreaterThan(before);
  });

  it('sửa tiền khoản đã ACTIVE → về PENDING_APPROVAL, ra khỏi số dư; sửa tên → giữ ACTIVE', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    const active = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);

    const renamed = await expenses.updateExpense(e.id, g.userIds[0], { version: active.version, title: 'Ăn tối' });
    expect(renamed.status).toBe('ACTIVE');

    const repriced = await expenses.updateExpense(e.id, g.userIds[0], { version: renamed.version, amount: '50000' });
    expect(repriced.status).toBe('PENDING_APPROVAL');
    expect(repriced.approvals.find((a) => a.memberId === g.memberIds[1])?.decision).toBe('PENDING');
    expect(Object.values(await balances.getBalances(g.groupId))).toEqual(['0', '0']);
  });

  it('ĐT-11: chốt thanh toán (khoá khoản ACTIVE) bỏ qua khoản đang chờ đồng thuận', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    expect(await expenses.lockAllActiveExpenses(g.groupId)).toBe(0);
    expect((await expenses.getExpenseDetail(e.id, g.userIds[0])).status).toBe('PENDING_APPROVAL');
  });

  it('từ chối → người tạo nhận EXPENSE_REJECTED; đủ đồng thuận → người tạo nhận EXPENSE_APPROVED', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    await expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'Sai số tiền');
    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);

    await eventually(async () => {
      const rows = await ds.query<{ type: string; body: string }[]>(
        `SELECT type, body FROM notifications WHERE user_id = $1 ORDER BY created_at`,
        [g.userIds[0]]
      );
      expect(rows.map((r) => r.type)).toEqual(['EXPENSE_REJECTED', 'EXPENSE_APPROVED']);
      expect(rows[0].body).toContain('Sai số tiền');
    });
  });

  it('/changes gửi kèm approvals; tổng chi chỉ tính khoản đã đồng thuận', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    const changes = await new SyncService(ds).getChanges(g.groupId, 0, 100);
    const row = changes.expenses.find((x) => x.id === e.id);
    expect(row.status).toBe('PENDING_APPROVAL');
    expect(row.approvals.map((a) => a.decision).sort()).toEqual(['APPROVED', 'PENDING']);
    expect(await expenses.getTotalSpent(g.groupId)).toBe('0');

    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(await expenses.getTotalSpent(g.groupId)).toBe('90000');
  });

  it('ĐT-09: còn khoản chưa đồng thuận → không rời nhóm, không lưu trữ', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    await expect(balances.assertMemberZero(g.groupId, g.memberIds[1])).rejects.toMatchObject({
      errorCode: 'UNAPPROVED_EXPENSES_EXIST'
    });
    await expect(balances.assertAllZero(g.groupId)).rejects.toMatchObject({
      errorCode: 'UNAPPROVED_EXPENSES_EXIST'
    });

    await expenses.deleteExpense(e.id, g.userIds[0]);
    await expect(balances.assertMemberZero(g.groupId, g.memberIds[1])).resolves.toBeUndefined();
  });
});
