import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, seedGroup } from 'src/test-support/integration-module';

/** Ràng buộc DB của spec định kỳ & nhắc nợ (Mục B2) — lớp chặn cuối khi service có lỗi. */
describe('recurring_rules / debt_reminder_sends — ràng buộc DB', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const insertRule = (
    groupId: string,
    createdBy: string,
    fields: {
      kind: string;
      frequency: string;
      payer?: string | null;
      splitType?: string | null;
      amount?: string | null;
    }
  ) =>
    ds.query(
      `INSERT INTO recurring_rules
         (group_id, title, kind, frequency, payer_member_id, default_split_type, amount,
          next_run_at, schedule_day, schedule_month, created_by)
       VALUES ($1, 'Lịch test', $2, $3, $4, $5, $6, now() + interval '1 day', 1, 1, $7)
       RETURNING id`,
      [
        groupId,
        fields.kind,
        fields.frequency,
        fields.payer ?? null,
        fields.splitType ?? null,
        fields.amount ?? null,
        createdBy
      ]
    );

  it('nhận lịch nhắc nợ hằng tháng không có trường khoản chi', async () => {
    const { groupId, userIds } = await seedGroup(ds, 2);
    await expect(
      insertRule(groupId, userIds[0], { kind: 'DEBT_REMINDER', frequency: 'MONTHLY' })
    ).resolves.toHaveLength(1);
  });

  it('chặn lịch nhắc nợ hằng ngày', async () => {
    const { groupId, userIds } = await seedGroup(ds, 2);
    await expect(insertRule(groupId, userIds[0], { kind: 'DEBT_REMINDER', frequency: 'DAILY' })).rejects.toThrow(
      /CHK_recurring_rules_kind_fields/
    );
  });

  it('chặn lịch nhắc nợ mang số tiền', async () => {
    const { groupId, userIds } = await seedGroup(ds, 2);
    await expect(
      insertRule(groupId, userIds[0], { kind: 'DEBT_REMINDER', frequency: 'MONTHLY', amount: '1000' })
    ).rejects.toThrow(/CHK_recurring_rules_kind_fields/);
  });

  it('chặn quy tắc chi định kỳ thiếu người phụ trách', async () => {
    const { groupId, userIds } = await seedGroup(ds, 2);
    await expect(
      insertRule(groupId, userIds[0], { kind: 'EXPENSE', frequency: 'MONTHLY', splitType: 'EQUAL' })
    ).rejects.toThrow(/CHK_recurring_rules_kind_fields/);
  });

  it('debt_reminder_sends: chèn trùng (nhóm, người, ngày) không trả dòng nào', async () => {
    const { groupId, userIds } = await seedGroup(ds, 2);
    const insert = () =>
      ds.query(
        `INSERT INTO debt_reminder_sends (group_id, user_id, sent_on) VALUES ($1, $2, '2026-11-10')
         ON CONFLICT DO NOTHING RETURNING user_id`,
        [groupId, userIds[1]]
      );
    await expect(insert()).resolves.toHaveLength(1);
    await expect(insert()).resolves.toHaveLength(0);
  });
});
