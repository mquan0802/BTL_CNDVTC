import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { SplitTypeDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { CreateRecurringRuleDto } from './dto/recurring.dto';
import { RecurringRuleEntity } from './entities/recurring-rule.entity';
import { DebtRemindersService } from './debt-reminders.service';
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
    kind: 'EXPENSE' as const,
    endsOn: null,
    pausedAt: null,
    pauseReason: null,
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
    save: jest.fn((entity: RecurringRunEntity) => Promise.resolve(entity)),
    update: jest.fn().mockResolvedValue({ affected: 0 })
  };
  const memberRepo = {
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
      { id: OWNER_MEMBER_ID, userId: OWNER_ID, role: 'OWNER' },
      { id: PAYER_MEMBER_ID, userId: PAYER_ID, role: 'MEMBER' }
    ]),
    getMembership: jest.fn().mockResolvedValue({ role: 'OWNER' })
  };
  const expensesService = {
    createExpenseOnce: jest.fn().mockResolvedValue({ id: 'expense-1' }),
    assertSplitValid: jest.fn()
  };
  const notificationsService = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
  const debtReminders = { sendDebtReminders: jest.fn().mockResolvedValue(undefined) };
  const service = new RecurringService(
    ruleRepo as unknown as Repository<RecurringRuleEntity>,
    runRepo as unknown as Repository<RecurringRunEntity>,
    memberRepo as unknown as Repository<GroupMemberEntity>,
    categoryRepo as unknown as Repository<ExpenseCategoryEntity>,
    groupsService as unknown as GroupsService,
    expensesService as unknown as ExpensesService,
    notificationsService as unknown as NotificationsService,
    debtReminders as unknown as DebtRemindersService
  );

  return {
    service,
    ruleRepo,
    runRepo,
    memberRepo,
    groupsService,
    expensesService,
    notificationsService,
    debtReminders
  };
}

describe('RecurringService', () => {
  // nextRunAt phải ở tương lai so với giờ máy — ghim giờ để các ngày cố định trong test không hết hạn theo lịch thật.
  let nowSpy: jest.SpyInstance<number, []>;
  beforeEach(() => {
    nowSpy = jest.spyOn(Date, 'now').mockReturnValue(new Date('2026-04-01T00:00:00.000Z').getTime());
  });
  afterEach(() => nowSpy.mockRestore());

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

  it('queues a RECURRING_EXPENSE_DUE reminder for the active payer and marks the run as notified', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const pending = makeRun({ id: 'generated-run', notificationSentAt: null });
    const { service, runRepo, notificationsService } = makeHarness(rule, pending);
    runRepo.find.mockResolvedValue([pending]);

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    await expect(build()).resolves.toEqual([
      expect.objectContaining({
        type: 'RECURRING_EXPENSE_DUE',
        recipientIds: [PAYER_ID],
        data: { type: 'RECURRING_EXPENSE_DUE', groupId: GROUP_ID, recurringRunId: pending.id }
      })
    ]);
    expect(pending.notificationSentAt).toBeInstanceOf(Date);
    expect(runRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ notificationSentAt: pending.notificationSentAt })
    );

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(notificationsService.notifyAfterCommit).toHaveBeenCalledTimes(1);
  });

  it('marks the run as notified without queueing when the payer has left the group', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const pending = makeRun({ id: 'generated-run', notificationSentAt: null });
    const { service, runRepo, memberRepo, notificationsService } = makeHarness(rule, pending);
    runRepo.find.mockResolvedValue([pending]);
    memberRepo.findOneBy.mockResolvedValue({ id: PAYER_MEMBER_ID, userId: PAYER_ID, leftAt: new Date() });

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
    expect(pending.notificationSentAt).toBeInstanceOf(Date);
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
      PAYER_ID,
      expect.objectContaining({ amount: '500', split: rule.defaultSplit }),
      expect.stringContaining(`recurring:${rule.id}:`)
    );
    expect(runRepo.save).toHaveBeenCalledTimes(2);
    expect(runRepo.save.mock.calls[0][0]).toMatchObject({ status: 'COMPLETED', expenseId: 'expense-1' });
    expect(rule.nextRunAt).toEqual(new Date('2026-04-11T12:00:00.000Z'));
  });

  it('notifies the payer when an automatic run creates an expense (payer is the actor, so expense notify skips them)', async () => {
    const rule = makeRule({ nextRunAt: new Date('2026-04-08T12:00:00.000Z') });
    const { service, notificationsService } = makeHarness(rule);

    await service.runRule(rule.id, new Date('2026-04-10T12:00:00.000Z'));

    expect(notificationsService.notifyAfterCommit).toHaveBeenCalledTimes(1);
    const inputs = await notificationsService.notifyAfterCommit.mock.calls[0][0]();
    expect(inputs).toEqual([
      expect.objectContaining({
        type: 'EXPENSE_PAID_BY_YOU',
        recipientIds: [PAYER_ID],
        data: { type: 'EXPENSE_CREATED', groupId: GROUP_ID, expenseId: 'expense-1' }
      })
    ]);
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

  const baseDto = (overrides: Partial<CreateRecurringRuleDto> = {}): CreateRecurringRuleDto => ({
    title: 'Tiền nhà',
    cadence: 'MONTHLY',
    paidByMemberId: PAYER_MEMBER_ID,
    defaultSplit: { kind: SplitTypeDto.EQUAL, participants: [OWNER_MEMBER_ID, PAYER_MEMBER_ID] },
    requiresConfirmation: false,
    amount: '4000000',
    nextRunAt: '2026-12-01T08:00:00+07:00',
    ...overrides
  });

  it('tạo lịch nhắc nợ chỉ với tên, chu kỳ, giờ chạy', async () => {
    const { service, ruleRepo } = makeHarness(makeRule());

    const result = await service.createRule(GROUP_ID, OWNER_ID, {
      kind: 'DEBT_REMINDER',
      title: 'Nhắc nợ mùng 5',
      cadence: 'MONTHLY',
      nextRunAt: '2026-12-05T20:00:00+07:00'
    });

    expect(ruleRepo.save.mock.calls[0][0]).toMatchObject({
      kind: 'DEBT_REMINDER',
      payerMemberId: null,
      defaultSplit: null,
      defaultSplitType: null,
      amount: null,
      scheduleDay: 5,
      scheduleMonth: 12
    });
    expect(result).toMatchObject({ kind: 'DEBT_REMINDER', endsOn: null, pausedAt: null });
  });

  it('chặn lịch nhắc nợ hằng ngày', async () => {
    const { service } = makeHarness(makeRule());
    await expect(
      service.createRule(GROUP_ID, OWNER_ID, {
        kind: 'DEBT_REMINDER',
        title: 'Nhắc',
        cadence: 'DAILY',
        nextRunAt: '2026-12-05T20:00:00+07:00'
      })
    ).rejects.toThrow('không được chạy hằng ngày');
  });

  it('chặn lịch nhắc nợ gửi kèm trường của khoản chi', async () => {
    const { service } = makeHarness(makeRule());
    await expect(
      service.createRule(GROUP_ID, OWNER_ID, {
        kind: 'DEBT_REMINDER',
        title: 'Nhắc',
        cadence: 'MONTHLY',
        amount: '1000',
        nextRunAt: '2026-12-05T20:00:00+07:00'
      })
    ).rejects.toThrow('Lịch nhắc nợ không nhận các trường: amount');
  });

  it('chặn khoản cần xác nhận chia theo số tiền cố định (EXACT)', async () => {
    const { service } = makeHarness(makeRule());
    await expect(
      service.createRule(
        GROUP_ID,
        OWNER_ID,
        baseDto({
          requiresConfirmation: true,
          amount: undefined,
          defaultSplit: { kind: SplitTypeDto.EXACT, amounts: { [OWNER_MEMBER_ID]: '1', [PAYER_MEMBER_ID]: '1' } }
        })
      )
    ).rejects.toThrow('không chia theo số tiền cố định được');
  });

  it('khoản tự động chia EXACT phải có tổng bằng số tiền', async () => {
    const { service } = makeHarness(makeRule());
    const split = (a: string, b: string) => ({
      kind: SplitTypeDto.EXACT,
      amounts: { [OWNER_MEMBER_ID]: a, [PAYER_MEMBER_ID]: b }
    });

    await expect(
      service.createRule(GROUP_ID, OWNER_ID, baseDto({ amount: '1000', defaultSplit: split('600', '300') }))
    ).rejects.toThrow('Tổng các phần chia phải bằng số tiền của quy tắc');
    await expect(
      service.createRule(GROUP_ID, OWNER_ID, baseDto({ amount: '1000', defaultSplit: split('600', '400') }))
    ).resolves.toMatchObject({ amount: '1000' });
  });

  it('chặn thời điểm chạy không ở tương lai, cả lúc tạo lẫn lúc sửa lịch', async () => {
    const { service } = makeHarness(makeRule());
    await expect(
      service.createRule(GROUP_ID, OWNER_ID, baseDto({ nextRunAt: '2026-04-01T07:00:00+07:00' }))
    ).rejects.toThrow('Thời điểm chạy phải sau thời điểm hiện tại');
    await expect(service.updateRule('rule-1', OWNER_ID, { nextRunAt: '2026-03-31T20:00:00+07:00' })).rejects.toThrow(
      'Thời điểm chạy phải sau thời điểm hiện tại'
    );
  });

  it('kiểm cách chia lúc lưu như khoản chi thường — lỗi (vd tổng % khác 100) chặn ngay, không đợi đến kỳ chạy', async () => {
    const { service, expensesService } = makeHarness(makeRule());
    const percents = { kind: SplitTypeDto.PERCENTAGE, percents: { [OWNER_MEMBER_ID]: 50, [PAYER_MEMBER_ID]: 40 } };
    expensesService.assertSplitValid.mockImplementation(() => {
      throw new BusinessException('INVALID_SPLIT', 'Tổng phần trăm phải đúng bằng 100% (hiện tại: 90%)');
    });

    await expect(
      service.createRule(
        GROUP_ID,
        OWNER_ID,
        baseDto({ requiresConfirmation: true, amount: undefined, defaultSplit: percents })
      )
    ).rejects.toThrow('Tổng phần trăm phải đúng bằng 100%');
    // Khoản cần xác nhận chưa có số tiền: kiểm với số tạm, chỉ để biết cách chia tính được.
    expect(expensesService.assertSplitValid).toHaveBeenCalledWith('100', PAYER_MEMBER_ID, percents);
  });

  it('chặn ngày kết thúc trước lần chạy kế tiếp, nhận đúng ngày đó', async () => {
    const { service } = makeHarness(makeRule());
    await expect(service.createRule(GROUP_ID, OWNER_ID, baseDto({ endsOn: '2026-11-30' }))).rejects.toThrow(
      'Ngày kết thúc phải từ lần chạy kế tiếp trở đi'
    );
    await expect(service.createRule(GROUP_ID, OWNER_ID, baseDto({ endsOn: '2026-12-01' }))).resolves.toMatchObject({
      endsOn: '2026-12-01'
    });
  });

  it('lịch nhắc nợ đến hạn: ghi kỳ COMPLETED không có khoản chi, gọi nhắc nợ, dời lịch', async () => {
    const rule = makeRule({
      kind: 'DEBT_REMINDER',
      frequency: 'WEEKLY',
      amount: null,
      defaultSplit: null,
      defaultSplitType: null,
      payerMemberId: null
    });
    const { service, runRepo, expensesService, debtReminders } = makeHarness(rule);
    const now = new Date('2026-04-08T12:00:00.000Z');

    await service.runDueRules(now);

    expect(runRepo.save.mock.calls[0][0]).toMatchObject({ status: 'COMPLETED', expenseId: null });
    expect(debtReminders.sendDebtReminders).toHaveBeenCalledWith(GROUP_ID, now);
    expect(expensesService.createExpenseOnce).not.toHaveBeenCalled();
    expect(rule.nextRunAt).toEqual(new Date('2026-04-15T12:00:00.000Z'));
  });

  it('lỗi nghiệp vụ khi tạo khoản chi: tự tạm dừng, ghi lý do, báo chủ nhóm', async () => {
    const rule = makeRule();
    const { service, expensesService, notificationsService } = makeHarness(rule);
    expensesService.createExpenseOnce.mockRejectedValue(
      new BusinessException('INVALID_SPLIT', 'Thành viên x không thuộc nhóm này hoặc đã rời nhóm')
    );

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(rule.pausedAt).toBeInstanceOf(Date);
    expect(rule.pauseReason).toBe('Thành viên x không thuộc nhóm này hoặc đã rời nhóm');
    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    await expect(build()).resolves.toEqual([
      expect.objectContaining({
        type: 'RECURRING_RULE_PAUSED',
        recipientIds: [OWNER_ID],
        data: { type: 'RECURRING_RULE_PAUSED', groupId: GROUP_ID, recurringRuleId: rule.id }
      })
    ]);
  });

  it('khoản cần xác nhận: người trả đã rời nhóm thì không sinh kỳ, tự tạm dừng và báo chủ nhóm', async () => {
    const rule = makeRule({ requiresConfirmation: true, amount: null });
    const { service, runRepo, groupsService, notificationsService } = makeHarness(rule);
    groupsService.getActiveMembers.mockResolvedValue([{ id: OWNER_MEMBER_ID, userId: OWNER_ID, role: 'OWNER' }]);

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(runRepo.save).not.toHaveBeenCalled();
    expect(rule.pausedAt).toBeInstanceOf(Date);
    expect(rule.pauseReason).toBe('Người trả tiền phải là thành viên đang hoạt động của nhóm');
    expect(rule.isActive).toBe(true);
    expect(notificationsService.notifyAfterCommit).toHaveBeenCalledTimes(1);
  });

  it('lỗi kỹ thuật thì không tạm dừng — phút sau thử lại', async () => {
    const rule = makeRule();
    const { service, expensesService, notificationsService } = makeHarness(rule);
    expensesService.createExpenseOnce.mockRejectedValue(new Error('Connection terminated unexpectedly'));

    await service.runDueRules(new Date('2026-04-10T12:00:00.000Z'));

    expect(rule.pausedAt).toBeNull();
    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('kỳ đúng ngày kết thúc vẫn chạy, rồi quy tắc tự ngừng', async () => {
    const rule = makeRule({
      frequency: 'MONTHLY',
      requiresConfirmation: true,
      amount: null,
      nextRunAt: new Date('2026-05-31T01:00:00.000Z'),
      scheduleDay: 31,
      scheduleMonth: 5,
      endsOn: '2026-05-31'
    });
    const { service, runRepo } = makeHarness(rule);

    await service.runDueRules(new Date('2026-05-31T01:00:00.000Z'));

    expect(runRepo.save.mock.calls[0][0]).toMatchObject({ status: 'PENDING', periodKey: '2026-05-31T01:00:00.000Z' });
    expect(rule.isActive).toBe(false);
  });

  it('kỳ đến hạn đã qua ngày kết thúc: không sinh kỳ, ngừng luôn', async () => {
    const rule = makeRule({
      frequency: 'MONTHLY',
      nextRunAt: new Date('2026-06-01T01:00:00.000Z'),
      scheduleDay: 1,
      scheduleMonth: 6,
      endsOn: '2026-05-31'
    });
    const { service, runRepo, expensesService } = makeHarness(rule);

    await service.runDueRules(new Date('2026-06-01T01:00:00.000Z'));

    expect(runRepo.save).not.toHaveBeenCalled();
    expect(expensesService.createExpenseOnce).not.toHaveBeenCalled();
    expect(rule.isActive).toBe(false);
  });

  it('sửa số tiền, giữ nguyên loại; người không phải chủ nhóm bị chặn', async () => {
    const rule = makeRule({ frequency: 'MONTHLY', nextRunAt: new Date('2026-12-01T01:00:00.000Z') });
    const { service, groupsService } = makeHarness(rule);

    await expect(service.updateRule(rule.id, OWNER_ID, { amount: '700' })).resolves.toMatchObject({
      amount: '700',
      kind: 'EXPENSE'
    });

    groupsService.getMembership.mockResolvedValue({ role: 'MEMBER' });
    await expect(service.updateRule(rule.id, PAYER_ID, { amount: '800' })).rejects.toThrow('Chỉ chủ nhóm');
  });

  it('sửa lịch nhắc nợ mà gửi trường khoản chi thì bị chặn', async () => {
    const rule = makeRule({
      kind: 'DEBT_REMINDER',
      frequency: 'MONTHLY',
      amount: null,
      defaultSplit: null,
      defaultSplitType: null,
      payerMemberId: null,
      nextRunAt: new Date('2026-12-05T13:00:00.000Z')
    });
    const { service } = makeHarness(rule);

    await expect(service.updateRule(rule.id, OWNER_ID, { paidByMemberId: PAYER_MEMBER_ID })).rejects.toThrow(
      'Lịch nhắc nợ không nhận các trường: paidByMemberId'
    );
  });

  it('đổi giờ chạy thì tính lại ngày/tháng gốc', async () => {
    const rule = makeRule({ frequency: 'MONTHLY', nextRunAt: new Date('2026-12-01T01:00:00.000Z') });
    const { service } = makeHarness(rule);

    await service.updateRule(rule.id, OWNER_ID, { nextRunAt: '2026-12-15T20:00:00+07:00' });

    expect(rule).toMatchObject({ scheduleDay: 15, scheduleMonth: 12, nextRunAt: new Date('2026-12-15T13:00:00.000Z') });
  });

  it('đổi chu kỳ mà không gửi giờ chạy thì neo lại ngày/tháng gốc theo kỳ kế tiếp hiện tại', async () => {
    // Lịch hằng ngày tạo ngày 8/4, giờ kỳ kế tiếp đã trôi tới 20/12 → đổi sang hằng tháng phải chạy ngày 20.
    const rule = makeRule({ frequency: 'DAILY', nextRunAt: new Date('2026-12-20T01:00:00.000Z') });
    const { service } = makeHarness(rule);

    await service.updateRule(rule.id, OWNER_ID, { cadence: 'MONTHLY' });

    expect(rule).toMatchObject({ frequency: 'MONTHLY', scheduleDay: 20, scheduleMonth: 12 });
  });

  it('tạm dừng ghi paused_at, lý do để trống', async () => {
    const rule = makeRule();
    const { service } = makeHarness(rule);

    await expect(service.pauseRule(rule.id, OWNER_ID)).resolves.toMatchObject({ pauseReason: null });
    expect(rule.pausedAt).toBeInstanceOf(Date);
  });

  it('chạy lại: không bù kỳ lỡ, kỳ kế tiếp tính từ hôm nay, giữ giờ cũ', async () => {
    const rule = makeRule({
      frequency: 'MONTHLY',
      nextRunAt: new Date('2026-03-01T01:00:00.000Z'),
      scheduleDay: 1,
      scheduleMonth: 3,
      pausedAt: new Date('2026-02-20T00:00:00.000Z'),
      pauseReason: 'Thành viên x đã rời nhóm'
    });
    const { service } = makeHarness(rule);

    await service.resumeRule(rule.id, OWNER_ID, new Date('2026-06-15T05:00:00.000Z'));

    expect(rule).toMatchObject({ pausedAt: null, pauseReason: null, nextRunAt: new Date('2026-07-01T01:00:00.000Z') });
  });

  it('chạy lại khi thành viên trong cách chia vẫn đã rời nhóm thì báo sửa trước', async () => {
    const rule = makeRule({ pausedAt: new Date(), pauseReason: 'đã rời nhóm' });
    const { service, groupsService } = makeHarness(rule);
    groupsService.getActiveMembers.mockResolvedValue([{ id: PAYER_MEMBER_ID, userId: PAYER_ID, role: 'MEMBER' }]);

    await expect(service.resumeRule(rule.id, OWNER_ID)).rejects.toThrow('đã rời nhóm');
    expect(rule.pausedAt).toBeInstanceOf(Date);
  });

  it('chạy lại khi kỳ kế tiếp đã qua ngày kết thúc thì báo lỗi', async () => {
    const rule = makeRule({
      frequency: 'MONTHLY',
      nextRunAt: new Date('2026-03-01T01:00:00.000Z'),
      scheduleDay: 1,
      scheduleMonth: 3,
      endsOn: '2026-06-30',
      pausedAt: new Date()
    });
    const { service } = makeHarness(rule);

    await expect(service.resumeRule(rule.id, OWNER_ID, new Date('2026-06-15T05:00:00.000Z'))).rejects.toThrow(
      'quá ngày kết thúc'
    );
  });

  it('ngừng hẳn thì skip mọi kỳ đang chờ của quy tắc', async () => {
    const rule = makeRule();
    const { service, runRepo } = makeHarness(rule);

    await service.deleteRule(rule.id, OWNER_ID);

    expect(rule.isActive).toBe(false);
    expect(runRepo.update).toHaveBeenCalledWith(
      { ruleId: rule.id, status: 'PENDING' },
      { status: 'SKIPPED', confirmedBy: OWNER_ID }
    );
  });

  it('lịch sử kỳ: thành viên xem được, mới nhất trước, tối đa 50', async () => {
    const rule = makeRule();
    const { service, runRepo } = makeHarness(rule);
    runRepo.find.mockResolvedValue([makeRun({ status: 'COMPLETED', expenseId: 'expense-1' })]);

    await expect(service.listRuns(rule.id, PAYER_ID)).resolves.toEqual([
      expect.objectContaining({ status: 'COMPLETED', expenseId: 'expense-1' })
    ]);
    expect(runRepo.find).toHaveBeenCalledWith({
      where: { ruleId: rule.id },
      order: { scheduledFor: 'DESC' },
      take: 50
    });
  });
});
