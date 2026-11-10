import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, seedGroup } from 'src/test-support/integration-module';
import { DebtRemindersService } from './debt-reminders.service';
import { RecurringService } from './recurring.service';

/**
 * KHÔNG gọi runDueRules() ở đây: DB tích hợp là Neon dùng chung, runDueRules quét mọi quy tắc của mọi nhóm.
 * Luôn gọi theo id (runRule) hoặc theo người dùng vừa seed.
 */
describe('RecurringService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: RecurringService;

  beforeAll(async () => {
    // Chặn lượt quét lúc khởi động phòng khi module được init.
    jest.spyOn(RecurringService.prototype, 'onModuleInit').mockImplementation(() => undefined);
    moduleRef = await createIntegrationModule({ providers: [RecurringService, DebtRemindersService] });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(RecurringService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  async function seedAutoRule(groupId: string, createdBy: string, payerMemberId: string, participants: string[]) {
    const [rule] = await ds.query<{ id: string }[]>(
      `INSERT INTO recurring_rules
         (group_id, title, kind, frequency, amount, default_split_type, default_split, payer_member_id,
          requires_confirmation, next_run_at, schedule_day, schedule_month, created_by)
       VALUES ($1, 'Tiền nhà', 'EXPENSE', 'MONTHLY', 300000, 'EQUAL', $2, $3, false,
               now() - interval '1 minute', 1, 1, $4)
       RETURNING id`,
      [groupId, JSON.stringify({ kind: 'EQUAL', participants }), payerMemberId, createdBy]
    );
    return rule.id;
  }

  it('thành viên trong cách chia đã rời nhóm: rollback kỳ + khoản chi, quy tắc tự tạm dừng có lý do', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    const ruleId = await seedAutoRule(groupId, userIds[0], memberIds[1], memberIds);
    await ds.query(`UPDATE group_members SET left_at = now() WHERE id = $1`, [memberIds[2]]);

    await service.runRule(ruleId, new Date());

    const [rule] = await ds.query<{ paused_at: Date | null; pause_reason: string | null; is_active: boolean }[]>(
      `SELECT paused_at, pause_reason, is_active FROM recurring_rules WHERE id = $1`,
      [ruleId]
    );
    expect(rule.paused_at).not.toBeNull();
    expect(rule.pause_reason).toMatch(/rời nhóm/);
    expect(rule.is_active).toBe(true);
    expect(await ds.query(`SELECT id FROM recurring_runs WHERE rule_id = $1`, [ruleId])).toHaveLength(0);
    expect(await ds.query(`SELECT id FROM expenses WHERE group_id = $1`, [groupId])).toHaveLength(0);
  });

  it('chế độ tự động: khoản chi do người phụ trách đứng tên', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    const ruleId = await seedAutoRule(groupId, userIds[0], memberIds[1], memberIds);

    await service.runRule(ruleId, new Date());

    const [expense] = await ds.query<{ created_by: string }[]>(`SELECT created_by FROM expenses WHERE group_id = $1`, [
      groupId
    ]);
    expect(expense.created_by).toBe(userIds[1]);
  });

  it('/pending: chỉ trả kỳ chờ của người phụ trách đang hoạt động, kèm số gợi ý', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    const [rule] = await ds.query<{ id: string }[]>(
      `INSERT INTO recurring_rules
         (group_id, title, kind, frequency, amount, default_split_type, default_split, payer_member_id,
          requires_confirmation, next_run_at, schedule_day, schedule_month, created_by)
       VALUES ($1, 'Tiền điện', 'EXPENSE', 'MONTHLY', 500000, 'EQUAL', $2, $3, true,
               now() + interval '1 month', 1, 1, $4)
       RETURNING id`,
      [groupId, JSON.stringify({ kind: 'EQUAL', participants: memberIds }), memberIds[1], userIds[0]]
    );
    await ds.query(
      `INSERT INTO recurring_runs (rule_id, period_key, scheduled_for, status)
       VALUES ($1, 'k1', now(), 'PENDING'), ($1, 'k2', now(), 'COMPLETED')`,
      [rule.id]
    );

    await expect(service.listPendingRuns(userIds[1])).resolves.toEqual([
      expect.objectContaining({ ruleId: rule.id, groupId, title: 'Tiền điện', amount: '500000', status: 'PENDING' })
    ]);
    await expect(service.listPendingRuns(userIds[0])).resolves.toEqual([]);

    await ds.query(`UPDATE group_members SET left_at = now() WHERE id = $1`, [memberIds[1]]);
    await expect(service.listPendingRuns(userIds[1])).resolves.toEqual([]);
  });
});
