import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { createIntegrationModule, eventually, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { DebtRemindersService } from './debt-reminders.service';

describe('DebtRemindersService — tích hợp Postgres thật', () => {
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

  it('hai lượt chạy song song cùng ngày: mỗi người nợ nhận đúng một tin, chủ nợ không nhận', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    await seedExpense(expenses, {
      groupId,
      payerUserId: userIds[0],
      payerMemberId: memberIds[0],
      participantMemberIds: memberIds,
      amount: '300000'
    });

    await Promise.all([reminders.sendDebtReminders(groupId), reminders.sendDebtReminders(groupId)]);
    await reminders.sendDebtReminders(groupId);

    await eventually(async () => {
      expect(await remindersOf(userIds[1])).toHaveLength(1);
      expect(await remindersOf(userIds[2])).toHaveLength(1);
    });
    expect(await remindersOf(userIds[0])).toHaveLength(0);
    const sends = await ds.query<{ user_id: string }[]>(`SELECT user_id FROM debt_reminder_sends WHERE group_id = $1`, [
      groupId
    ]);
    expect(sends).toHaveLength(2);
  });
});
