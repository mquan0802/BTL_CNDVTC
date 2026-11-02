import { Repository } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { SplitTypeDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { PushNotification, PushNotificationsService } from 'src/modules/notifications/push-notifications.service';
import { CreateRecurringRuleDto } from './dto/recurring.dto';
import { RecurringRuleEntity } from './entities/recurring-rule.entity';
import { RecurringRunEntity } from './entities/recurring-run.entity';
import { RecurringService } from './recurring.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

const GROUP_ID = 'group-1';
const OWNER_ID = 'owner-1';
const PAYER_ID = 'payer-1';
const OWNER_MEMBER_ID = 'owner-member-1';
const PAYER_MEMBER_ID = 'payer-member-1';

function makeRule(overrides: Partial<RecurringRuleEntity> = {}): RecurringRuleEntity {
  return Object.assign(new RecurringRuleEntity(), {
    id: 'rule-1',
    groupId: GROUP_ID,
    title: 'Rent',
    categoryId: null,
    frequency: 'DAILY' as const,
    amount: '500',
    defaultSplitType: 'EQUAL',
    defaultSplit: { kind: SplitTypeDto.EQUAL, participants: [OWNER_MEMBER_ID, PAYER_MEMBER_ID] },
    payerMemberId: PAYER_MEMBER_ID,
    requiresConfirmation: false,
    isActive: true,
    nextRunAt: new Date('2026-04-08T12:00:00.000Z'),
    scheduleDay: 8,
    scheduleMonth: 4,
    lastRunAt: null,
    createdBy: OWNER_ID,
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

function makeRun(overrides: Partial<RecurringRunEntity> = {}): RecurringRunEntity {
  return Object.assign(new RecurringRunEntity(), {
    id: 'run-1',
    ruleId: 'rule-1',
    periodKey: '2026-04-10T12:00:00.000Z',
    scheduledFor: new Date('2026-04-10T12:00:00.000Z'),
    status: 'PENDING' as const,
    expenseId: null,
    confirmedBy: null,
    notificationSentAt: null,
    createdAt: new Date('2026-04-10T12:00:00.000Z'),
    ...overrides
  });
}

function makeHarness(rule: RecurringRuleEntity, run?: RecurringRunEntity) {
  const ruleRepo = {
    create: jest.fn((data: Partial<RecurringRuleEntity>) => Object.assign(new RecurringRuleEntity(), data)),
    find: jest.fn().mockResolvedValue([]),
    findBy: jest.fn().mockResolvedValue([]),
    findOne: jest.fn(() => Promise.resolve(rule)),
    findOneBy: jest.fn().mockResolvedValue(rule),
    save: jest.fn((entity: RecurringRuleEntity) => Promise.resolve(entity)),
    createQueryBuilder: jest.fn(() => {
      const query = {
        select: jest.fn().mockReturnThis(),
        where: jest.fn().mockReturnThis(),
        andWhere: jest.fn().mockReturnThis(),
        orderBy: jest.fn().mockReturnThis(),
        take: jest.fn().mockReturnThis(),
        getRawMany: jest.fn().mockResolvedValue([{ id: rule.id }])
      };
      return query;
    })
  };
  const runRepo = {
    create: jest.fn((data: Partial<RecurringRunEntity>) =>
      Object.assign(new RecurringRunEntity(), { id: 'generated-run' }, data)
    ),
    find: jest.fn().mockResolvedValue([]),
    findOne: jest.fn().mockResolvedValue(run ?? null),
    save: jest.fn((entity: RecurringRunEntity) => Promise.resolve(entity))
  };
  const memberRepo = {
    findBy: jest.fn().mockResolvedValue([]),
    findOneBy: jest.fn().mockResolvedValue({
      id: PAYER_MEMBER_ID,
      groupId: GROUP_ID,
      userId: PAYER_ID,
      leftAt: null
    })
  };
  const categoryRepo = { findOneBy: jest.fn().mockResolvedValue(null) };
  const groupsService = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    getActiveMembers: jest.fn().mockResolvedValue([
      { id: OWNER_MEMBER_ID, userId: OWNER_ID },
      { id: PAYER_MEMBER_ID, userId: PAYER_ID }
    ]),
    getMembership: jest.fn().mockResolvedValue({ role: 'OWNER' })
  };
  const expensesService = { createExpenseOnce: jest.fn().mockResolvedValue({ id: 'expense-1' }) };
  const pushNotifications = {
    sendToUser: jest.fn<Promise<number>, [string, PushNotification]>().mockResolvedValue(1)
  };
  const service = new RecurringService(
    ruleRepo as unknown as Repository<RecurringRuleEntity>,
    runRepo as unknown as Repository<RecurringRunEntity>,
    memberRepo as unknown as Repository<GroupMemberEntity>,
    categoryRepo as unknown as Repository<ExpenseCategoryEntity>,
    groupsService as unknown as GroupsService,
    expensesService as unknown as ExpensesService,
    pushNotifications as unknown as PushNotificationsService
  );

  return { service, ruleRepo, runRepo, memberRepo, groupsService, expensesService, pushNotifications };
}

describe('RecurringService', () => {
  it('creates a pending confirmation without creating an expense or changing balances', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const { service, runRepo, expensesService, ruleRepo } = makeHarness(rule);

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(runRepo.save).toHaveBeenCalledTimes(1);
    expect(runRepo.save.mock.calls[0][0]).toMatchObject({
      ruleId: rule.id,
      status: 'PENDING',
      periodKey: '2026-04-10T12:00:00.000Z'
    });
    expect(expensesService.createExpenseOnce).not.toHaveBeenCalled();
    expect(ruleRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ nextRunAt: new Date('2026-04-11T12:00:00.000Z') })
    );
  });

  it('sends an FCM reminder to the active payer and records successful delivery', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const pending = makeRun({ id: 'generated-run', notificationSentAt: null });
    const { service, runRepo, pushNotifications } = makeHarness(rule, pending);
    runRepo.find.mockResolvedValue([pending]);

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    const [notifiedUserId, notification] = pushNotifications.sendToUser.mock.calls[0];
    expect(notifiedUserId).toBe(PAYER_ID);
    expect(notification.data).toEqual(
      expect.objectContaining({ type: 'RECURRING_CONFIRMATION', recurringRunId: pending.id })
    );
    expect(pending.notificationSentAt).toBeInstanceOf(Date);
    expect(runRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ notificationSentAt: pending.notificationSentAt })
    );

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(pushNotifications.sendToUser).toHaveBeenCalledTimes(1);
  });

  it('makes a due confirmation available to its active responsible member', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const pending = makeRun();
    const { service, ruleRepo, runRepo, memberRepo } = makeHarness(rule);
    runRepo.find.mockResolvedValue([pending]);
    ruleRepo.findBy.mockResolvedValue([rule]);
    memberRepo.findBy.mockResolvedValue([
      Object.assign(new GroupMemberEntity(), {
        id: PAYER_MEMBER_ID,
        groupId: GROUP_ID,
        userId: PAYER_ID,
        role: 'MEMBER',
        joinedAt: new Date('2026-01-01T00:00:00.000Z'),
        leftAt: null
      })
    ]);

    await expect(service.listPendingRuns(PAYER_ID)).resolves.toEqual([
      expect.objectContaining({ id: pending.id, ruleId: rule.id, groupId: GROUP_ID, status: 'PENDING' })
    ]);
    await expect(service.listPendingRuns(OWNER_ID)).resolves.toEqual([]);
  });

  it('confirms using the actual amount, stored split and confirming user as expense author', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const run = makeRun();
    const { service, expensesService } = makeHarness(rule, run);

    const result = await service.confirmRun(run.id, PAYER_ID, { amount: '625' });

    expect(expensesService.createExpenseOnce).toHaveBeenCalledWith(
      GROUP_ID,
      PAYER_ID,
      expect.objectContaining({
        amount: '625',
        paidByMemberId: PAYER_MEMBER_ID,
        spentAt: run.scheduledFor.toISOString(),
        split: rule.defaultSplit
      }),
      `recurring:${rule.id}:${run.periodKey}`
    );
    expect(result).toMatchObject({ status: 'COMPLETED', expenseId: 'expense-1' });
  });

  it('creates automatic expenses immediately and only once when a rule is scanned repeatedly', async () => {
    const now = new Date('2026-04-10T12:00:00.000Z');
    const rule = makeRule({ nextRunAt: new Date('2026-04-08T12:00:00.000Z') });
    const { service, expensesService, runRepo, ruleRepo } = makeHarness(rule);
    ruleRepo.createQueryBuilder.mockImplementation(() => {
      const query = {
        select: jest.fn().mockReturnThis(),
        where: jest.fn().mockReturnThis(),
        andWhere: jest.fn().mockReturnThis(),
        orderBy: jest.fn().mockReturnThis(),
        take: jest.fn().mockReturnThis(),
        getRawMany: jest.fn().mockResolvedValue([{ id: rule.id }])
      };
      return query;
    });

    await service.runDueRules(now);
    await service.runDueRules(now);

    expect(expensesService.createExpenseOnce).toHaveBeenCalledTimes(1);
    expect(expensesService.createExpenseOnce).toHaveBeenCalledWith(
      GROUP_ID,
      OWNER_ID,
      expect.objectContaining({ amount: '500', split: rule.defaultSplit }),
      expect.stringContaining(`recurring:${rule.id}:`)
    );
    expect(runRepo.save).toHaveBeenCalledTimes(2);
    expect(runRepo.save.mock.calls[0][0]).toMatchObject({ status: 'COMPLETED', expenseId: 'expense-1' });
    expect(rule.nextRunAt).toEqual(new Date('2026-04-11T12:00:00.000Z'));
  });

  it('notifies active group members when an automatic recurring expense is created', async () => {
    const rule = makeRule();
    const createdRun = makeRun({
      id: 'generated-run',
      status: 'COMPLETED',
      expenseId: 'expense-1',
      notificationSentAt: null
    });
    const { service, runRepo, groupsService, pushNotifications } = makeHarness(rule, createdRun);
    runRepo.find.mockResolvedValue([createdRun]);
    groupsService.getActiveMembers.mockResolvedValue([
      { id: OWNER_MEMBER_ID, userId: OWNER_ID },
      { id: PAYER_MEMBER_ID, userId: PAYER_ID },
      { id: 'another-member', userId: OWNER_ID }
    ]);

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(pushNotifications.sendToUser).toHaveBeenCalledTimes(2);
    const [notifiedUserId, notification] = pushNotifications.sendToUser.mock.calls[0];
    expect(notifiedUserId).toBe(OWNER_ID);
    expect(notification.data).toEqual({
      type: 'RECURRING_EXPENSE_CREATED',
      recurringRunId: createdRun.id,
      ruleId: rule.id,
      groupId: rule.groupId
    });
    expect(createdRun.notificationSentAt).toBeInstanceOf(Date);
  });

  it('does not process overlapping scheduler scans in the same backend instance', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const { service, ruleRepo, runRepo } = makeHarness(rule);
    let finishScan: (ids: { id: string }[]) => void = () => undefined;
    ruleRepo.createQueryBuilder.mockImplementation(() => {
      const query = {
        select: jest.fn().mockReturnThis(),
        where: jest.fn().mockReturnThis(),
        andWhere: jest.fn().mockReturnThis(),
        orderBy: jest.fn().mockReturnThis(),
        take: jest.fn().mockReturnThis(),
        getRawMany: jest.fn(
          () =>
            new Promise<{ id: string }[]>((resolve) => {
              finishScan = resolve;
            })
        )
      };
      return query;
    });

    const scan = service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));
    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));
    finishScan([{ id: rule.id }]);
    await scan;

    expect(ruleRepo.createQueryBuilder).toHaveBeenCalledTimes(1);
    expect(runRepo.save).toHaveBeenCalledTimes(1);
  });

  it('skips older missed periods and processes only the latest due monthly period', async () => {
    const now = new Date('2026-04-30T16:59:59.000Z');
    const rule = makeRule({
      frequency: 'MONTHLY',
      nextRunAt: new Date('2026-01-31T16:59:59.000Z'),
      scheduleDay: 31,
      scheduleMonth: 1
    });
    const { service, runRepo } = makeHarness(rule);

    await service.runDueRules(now);

    expect(runRepo.save.mock.calls[0][0]).toMatchObject({
      periodKey: '2026-04-30T16:59:59.000Z',
      scheduledFor: new Date('2026-04-30T16:59:59.000Z')
    });
    expect(rule.nextRunAt).toEqual(new Date('2026-05-31T16:59:59.000Z'));
  });

  it('requires an amount for automatic rules', async () => {
    const { service } = makeHarness(makeRule());
    const dto: CreateRecurringRuleDto = {
      title: 'Rent',
      cadence: 'MONTHLY',
      paidByMemberId: PAYER_MEMBER_ID,
      defaultSplit: { kind: SplitTypeDto.EQUAL, participants: [OWNER_MEMBER_ID, PAYER_MEMBER_ID] },
      requiresConfirmation: false,
      nextRunAt: '2026-04-10T12:00:00Z'
    };

    await expect(service.createRule(GROUP_ID, OWNER_ID, dto)).rejects.toThrow('cần có amount cố định');
  });
});
