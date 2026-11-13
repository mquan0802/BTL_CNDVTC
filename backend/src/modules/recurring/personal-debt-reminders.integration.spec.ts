import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import {
  createIntegrationModule,
  eventually,
  membershipOf,
  seedExpense,
  seedGroup
} from 'src/test-support/integration-module';
import { DebtRemindersService } from './debt-reminders.service';

describe('Nhắc nợ cá nhân — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let reminders: DebtRemindersService;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [DebtRemindersService] });
    ds = moduleRef.get(DataSource);
    reminders = moduleRef.get(DebtRemindersService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const remindersOf = (userId: string) =>
    ds.query<{ id: string }[]>(`SELECT id FROM notifications WHERE user_id = $1 AND type = 'DEBT_REMINDER'`, [userId]);

  /** A trả 300.000 chia đều 3 người → B, C mỗi người nợ A 100.000. */
  async function oneCreditor() {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    await seedExpense(expenses, {
      groupId,
      payerUserId: userIds[0],
      payerMemberId: memberIds[0],
      participantMemberIds: memberIds,
      amount: '300000'
    });
    return { userIds, memberIds, a: await membershipOf(ds, groupId, userIds[0]) };
  }

  it('liệt kê người nợ mình có phân trang; nhắc xong thì cờ remindedToday bật', async () => {
    const { memberIds, a } = await oneCreditor();

    const page1 = await reminders.listDebtors(a, 1, 1);
    const page2 = await reminders.listDebtors(a, 2, 1);
    expect(page1.total).toBe(2);
    expect([page1.items[0].memberId, page2.items[0].memberId].sort()).toEqual([memberIds[1], memberIds[2]].sort());
    expect(page1.items[0]).toMatchObject({ amount: '100000', remindedToday: false });

    await reminders.remindDebtors(a, { debtorMemberIds: [page1.items[0].memberId] });

    const after = await reminders.listDebtors(a, 1, 20);
    const flags = Object.fromEntries(after.items.map((i) => [i.memberId, i.remindedToday]));
    expect(flags).toEqual({ [page1.items[0].memberId]: true, [page2.items[0].memberId]: false });
  });

  it('nhắc lần hai trong ngày → alreadyReminded, không thêm thông báo; chính mình → notOwing', async () => {
    const { userIds, memberIds, a } = await oneCreditor();

    const first = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] });
    const second = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1], memberIds[0]] });

    expect(first).toEqual({ sent: [memberIds[1]], alreadyReminded: [], notOwing: [] });
    expect(second).toEqual({ sent: [], alreadyReminded: [memberIds[1]], notOwing: [memberIds[0]] });
    await eventually(async () => expect(await remindersOf(userIds[1])).toHaveLength(1));
  });

  it('hai chủ nợ cùng nhắc một người nợ trong ngày: cả hai đều gửi được', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    // A trả 100.000 cho C, B trả 100.000 cho C → C nợ A 100.000 và nợ B 100.000.
    for (const payer of [0, 1]) {
      await seedExpense(expenses, {
        groupId,
        payerUserId: userIds[payer],
        payerMemberId: memberIds[payer],
        participantMemberIds: [memberIds[2]],
        amount: '100000'
      });
    }
    const a = await membershipOf(ds, groupId, userIds[0]);
    const b = await membershipOf(ds, groupId, userIds[1]);

    const byA = await reminders.remindDebtors(a, { all: true });
    const byB = await reminders.remindDebtors(b, { all: true });

    expect(byA.sent).toEqual([memberIds[2]]);
    expect(byB.sent).toEqual([memberIds[2]]);
    await eventually(async () => expect(await remindersOf(userIds[2])).toHaveLength(2));
  });

  it('sang ngày mới (giờ VN) thì nhắc lại được', async () => {
    const { memberIds, a } = await oneCreditor();
    const today = new Date('2026-11-13T05:00:00.000Z');
    const tomorrow = new Date('2026-11-14T05:00:00.000Z');

    await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }, today);
    const next = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }, tomorrow);

    expect(next.sent).toEqual([memberIds[1]]);
  });

  it('hai request song song cùng cặp: đúng một request gửi', async () => {
    const { memberIds, a } = await oneCreditor();

    const results = await Promise.all([
      reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }),
      reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] })
    ]);

    expect(results.flatMap((r) => r.sent)).toEqual([memberIds[1]]);
    expect(results.flatMap((r) => r.alreadyReminded)).toEqual([memberIds[1]]);
  });
});
