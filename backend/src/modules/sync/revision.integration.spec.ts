import { TestingModule } from '@nestjs/testing';
import { DataSource, QueryRunner } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { BACKFILL_REVISIONS_SQL } from 'src/database/migrations/1757700025000-AddGroupRevision';
import { createIntegrationModule, membershipOf, seedExpense, seedGroup } from 'src/test-support/integration-module';

describe('revision của nhóm — trigger (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let settlements: SettlementsService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    settlements = moduleRef.get(SettlementsService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const groupRevision = async (groupId: string) =>
    Number(
      (await ds.query<{ revision: string }[]>(`SELECT revision FROM groups WHERE id = $1`, [groupId]))[0].revision
    );
  const rowRevision = async (table: 'expenses' | 'settlements', id: string) =>
    Number((await ds.query<{ revision: string }[]>(`SELECT revision FROM ${table} WHERE id = $1`, [id]))[0].revision);

  async function setup() {
    const g = await seedGroup(ds, 2);
    const [a, b] = g.userIds.map((userId, i) => ({ userId, memberId: g.memberIds[i] }));
    const expense = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: a.userId,
      payerMemberId: a.memberId,
      participantMemberIds: g.memberIds,
      amount: '100000'
    });
    return { groupId: g.groupId, a, b, expenseId: expense.id };
  }

  it('tạo khoản chi: revision nhóm tăng và dòng khoản chi mang đúng số đó', async () => {
    const ctx = await setup();
    const rev = await groupRevision(ctx.groupId);
    expect(rev).toBeGreaterThan(0);
    expect(await rowRevision('expenses', ctx.expenseId)).toBe(rev);
  });

  it('sửa tiêu đề, sửa phần chia, xóa: mỗi lần đều tăng revision của khoản chi', async () => {
    const ctx = await setup();
    const r0 = await rowRevision('expenses', ctx.expenseId);

    await expenses.updateExpense(ctx.expenseId, ctx.a.userId, { version: 1, title: 'Đổi tên' });
    const r1 = await rowRevision('expenses', ctx.expenseId);
    expect(r1).toBeGreaterThan(r0);

    await expenses.updateExpense(ctx.expenseId, ctx.a.userId, {
      version: 2,
      split: { kind: 'EQUAL', participants: [ctx.a.memberId] }
    } as never);
    const r2 = await rowRevision('expenses', ctx.expenseId);
    expect(r2).toBeGreaterThan(r1);

    await expenses.deleteExpense(ctx.expenseId, ctx.a.userId);
    expect(await rowRevision('expenses', ctx.expenseId)).toBeGreaterThan(r2);
    expect(await groupRevision(ctx.groupId)).toBe(await rowRevision('expenses', ctx.expenseId));
  });

  it('hoàn tất thanh toán khóa N khoản chi → N số khác nhau, cộng một số cho dòng thanh toán', async () => {
    const ctx = await setup();
    const second = await seedExpense(expenses, {
      groupId: ctx.groupId,
      payerUserId: ctx.a.userId,
      payerMemberId: ctx.a.memberId,
      participantMemberIds: [ctx.a.memberId, ctx.b.memberId],
      amount: '20000'
    });
    const before = await groupRevision(ctx.groupId);

    const bMembership = await membershipOf(ds, ctx.groupId, ctx.b.userId);
    const s = await settlements.createManual(bMembership, { toMemberId: ctx.a.memberId, amount: '10000' });
    await settlements.confirm(s.id, ctx.a.userId);

    const revs = [
      await rowRevision('expenses', ctx.expenseId),
      await rowRevision('expenses', second.id),
      await rowRevision('settlements', s.id)
    ];
    expect(new Set(revs).size).toBe(3);
    revs.forEach((r) => expect(r).toBeGreaterThan(before));
    expect(await groupRevision(ctx.groupId)).toBe(Math.max(...revs));
  });

  it('transaction bắt đầu trước nhưng commit sau vẫn nhận revision lớn hơn (khác updated_at)', async () => {
    const g = await seedGroup(ds, 1);
    const insert = (qr: QueryRunner) =>
      qr.query(
        `INSERT INTO expenses (group_id, title, paid_by_member_id, created_by, amount, split_type, spent_at)
         VALUES ($1, 'x', $2, $3, 1000, 'EQUAL', now()) RETURNING revision, updated_at`,
        [g.groupId, g.memberIds[0], g.userIds[0]]
      ) as Promise<{ revision: string; updated_at: Date }[]>;

    const early = ds.createQueryRunner();
    const late = ds.createQueryRunner();
    await early.connect();
    await late.connect();
    try {
      await early.startTransaction();
      await early.query('SELECT 1'); // chốt thời điểm bắt đầu của `early`
      await new Promise((r) => setTimeout(r, 50));

      await late.startTransaction();
      const [lateRow] = await insert(late);
      await late.commitTransaction();

      const [earlyRow] = await insert(early);
      await early.commitTransaction();

      // updated_at = thời điểm transaction BẮT ĐẦU → bản commit sau lại mang mốc nhỏ hơn.
      expect(new Date(earlyRow.updated_at).getTime()).toBeLessThan(new Date(lateRow.updated_at).getTime());
      // revision theo thứ tự commit → bản commit sau luôn lớn hơn.
      expect(Number(earlyRow.revision)).toBeGreaterThan(Number(lateRow.revision));
    } finally {
      await early.release();
      await late.release();
    }
  });

  it('BACKFILL_REVISIONS_SQL đánh số dữ liệu cũ: không trùng trong nhóm, groups.revision = số lớn nhất', async () => {
    const ctx = await setup();
    await seedExpense(expenses, {
      groupId: ctx.groupId,
      payerUserId: ctx.a.userId,
      payerMemberId: ctx.a.memberId,
      participantMemberIds: [ctx.a.memberId],
      amount: '5000'
    });

    await ds.query(`ALTER TABLE expenses DISABLE TRIGGER trg_expenses_revision`);
    await ds.query(`ALTER TABLE settlements DISABLE TRIGGER trg_settlements_revision`);
    try {
      await ds.query(`UPDATE expenses SET revision = 0 WHERE group_id = $1`, [ctx.groupId]);
      await ds.query(`UPDATE groups SET revision = 0 WHERE id = $1`, [ctx.groupId]);
      await ds.query(BACKFILL_REVISIONS_SQL);
    } finally {
      await ds.query(`ALTER TABLE expenses ENABLE TRIGGER trg_expenses_revision`);
      await ds.query(`ALTER TABLE settlements ENABLE TRIGGER trg_settlements_revision`);
    }

    const rows = await ds.query<{ revision: string }[]>(`SELECT revision FROM expenses WHERE group_id = $1`, [
      ctx.groupId
    ]);
    const revs = rows.map((r) => Number(r.revision));
    expect(revs.every((r) => r > 0)).toBe(true);
    expect(new Set(revs).size).toBe(revs.length);
    expect(await groupRevision(ctx.groupId)).toBe(Math.max(...revs));
  });
});
