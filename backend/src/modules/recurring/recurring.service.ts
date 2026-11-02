import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleInit
} from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { parseMoney } from 'src/common/money';
import { CreateExpenseDto, SplitTypeDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { PushNotificationsService } from 'src/modules/notifications/push-notifications.service';
import {
  ConfirmRecurringRunDto,
  CreateRecurringRuleDto,
  PendingRecurringRunResponseDto,
  RecurringRuleResponseDto,
  RecurringRunResponseDto
} from './dto/recurring.dto';
import { RecurringRuleEntity, RecurringFrequency } from './entities/recurring-rule.entity';
import { RecurringRunEntity } from './entities/recurring-run.entity';

const VIETNAM_TIME_ZONE = 'Asia/Ho_Chi_Minh';
const MAX_DUE_RULES_PER_SCAN = 100;
const OFFSET_SUFFIX = /(?:Z|[+-]\d{2}:\d{2})$/i;

interface DueRuleId {
  id: string;
}

interface DueOccurrence {
  dueAt: Date;
  nextAt: Date;
}

@Injectable()
export class RecurringService implements OnModuleInit {
  private readonly logger = new Logger(RecurringService.name);
  private scanInProgress = false;

  constructor(
    @InjectRepository(RecurringRuleEntity) private readonly ruleRepo: Repository<RecurringRuleEntity>,
    @InjectRepository(RecurringRunEntity) private readonly runRepo: Repository<RecurringRunEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(ExpenseCategoryEntity) private readonly categoryRepo: Repository<ExpenseCategoryEntity>,
    private readonly groupsService: GroupsService,
    private readonly expensesService: ExpensesService,
    private readonly pushNotifications: PushNotificationsService
  ) {}

  onModuleInit(): void {
    void this.runDueRules().catch((error: unknown) => {
      this.logger.error('Quét quy tắc định kỳ lúc khởi động thất bại', this.errorDetails(error));
    });
  }

  @Cron('* * * * *', { name: 'recurring-rules', waitForCompletion: true })
  async scanRecurringRules(): Promise<void> {
    try {
      await this.runDueRules();
    } catch (error) {
      this.logger.error('Quét quy tắc định kỳ thất bại', this.errorDetails(error));
    }
  }

  async createRule(
    groupId: string,
    actorUserId: string,
    dto: CreateRecurringRuleDto
  ): Promise<RecurringRuleResponseDto> {
    await this.groupsService.assertGroupWritable(groupId);
    const requiresConfirmation = dto.requiresConfirmation ?? true;
    if (!requiresConfirmation && dto.amount === undefined) {
      throw new BadRequestException('Quy tắc tự động cần có amount cố định');
    }
    if (dto.amount !== undefined && parseMoney(dto.amount) <= 0n) {
      throw new BadRequestException('Số tiền của quy tắc phải lớn hơn 0');
    }
    if (!OFFSET_SUFFIX.test(dto.nextRunAt) || !Number.isFinite(new Date(dto.nextRunAt).getTime())) {
      throw new BadRequestException('nextRunAt phải là thời điểm ISO 8601 có múi giờ');
    }

    const activeMembers = await this.groupsService.getActiveMembers(groupId);
    const membersById = new Map(activeMembers.map((member) => [member.id, member]));
    if (!membersById.has(dto.paidByMemberId)) {
      throw new BadRequestException('Người trả tiền phải là thành viên đang hoạt động của nhóm');
    }
    for (const memberId of this.splitMemberIds(dto.defaultSplit)) {
      if (!membersById.has(memberId)) {
        throw new BadRequestException(`Thành viên chia tiền ${memberId} không hoạt động trong nhóm`);
      }
    }

    if (dto.category) {
      const category = await this.categoryRepo.findOneBy({ id: dto.category, groupId });
      if (!category) throw new BadRequestException('Danh mục không thuộc nhóm này');
    }

    const nextRunAt = new Date(dto.nextRunAt);
    const [, scheduleMonth, scheduleDay] = this.vietnamDateParts(nextRunAt);
    const rule = await this.ruleRepo.save(
      this.ruleRepo.create({
        groupId,
        title: dto.title.trim(),
        categoryId: dto.category ?? null,
        frequency: dto.cadence,
        amount: dto.amount ?? null,
        defaultSplitType: dto.defaultSplit.kind,
        defaultSplit: dto.defaultSplit,
        payerMemberId: dto.paidByMemberId,
        requiresConfirmation,
        isActive: true,
        nextRunAt,
        scheduleDay,
        scheduleMonth,
        lastRunAt: null,
        createdBy: actorUserId
      })
    );
    return this.toRuleResponse(rule);
  }

  async listRules(groupId: string): Promise<RecurringRuleResponseDto[]> {
    const rules = await this.ruleRepo.find({ where: { groupId, isActive: true }, order: { nextRunAt: 'ASC' } });
    return rules.map((rule) => this.toRuleResponse(rule));
  }

  async deleteRule(ruleId: string, actorUserId: string): Promise<void> {
    const rule = await this.ruleRepo.findOneBy({ id: ruleId });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');
    await this.assertOwner(rule.groupId, actorUserId);
    if (rule.isActive) {
      rule.isActive = false;
      await this.ruleRepo.save(rule);
    }
  }

  async listPendingRuns(userId: string): Promise<PendingRecurringRunResponseDto[]> {
    const runs = await this.runRepo.find({ where: { status: 'PENDING' }, order: { scheduledFor: 'ASC' } });
    if (!runs.length) return [];

    const rules = await this.ruleRepo.findBy({ id: In([...new Set(runs.map((run) => run.ruleId))]) });
    const rulesById = new Map(rules.map((rule) => [rule.id, rule]));
    const payerIds = [...new Set(rules.map((rule) => rule.payerMemberId))];
    const payers = payerIds.length ? await this.memberRepo.findBy({ id: In(payerIds) }) : [];
    const payerById = new Map(payers.map((member) => [member.id, member]));

    return runs
      .filter((run) => {
        const rule = rulesById.get(run.ruleId);
        const payer = rule ? payerById.get(rule.payerMemberId) : undefined;
        return rule && payer?.userId === userId && payer.leftAt === null;
      })
      .map((run) => {
        const rule = rulesById.get(run.ruleId);
        if (!rule) throw new Error(`Thiếu quy tắc ${run.ruleId} của kỳ định kỳ ${run.id}`);
        return {
          id: run.id,
          ruleId: rule.id,
          groupId: rule.groupId,
          title: rule.title,
          periodKey: run.periodKey,
          scheduledFor: run.scheduledFor,
          status: 'PENDING' as const
        };
      });
  }

  @Transactional()
  async confirmRun(runId: string, actorUserId: string, dto: ConfirmRecurringRunDto): Promise<RecurringRunResponseDto> {
    if (parseMoney(dto.amount) <= 0n) throw new BadRequestException('Số tiền thực tế phải lớn hơn 0');
    const run = await this.runRepo.findOne({ where: { id: runId }, lock: { mode: 'pessimistic_write' } });
    if (!run) throw new NotFoundException('Không tìm thấy kỳ chi tiêu định kỳ');
    if (run.status !== 'PENDING') throw new BadRequestException('Kỳ chi tiêu này không còn ở trạng thái chờ xác nhận');
    const rule = await this.ruleRepo.findOneBy({ id: run.ruleId });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');

    await this.assertPayer(rule, actorUserId);
    const expense = await this.createExpenseForRun(rule, run, dto.amount, actorUserId);
    run.status = 'COMPLETED';
    run.expenseId = expense.id;
    run.confirmedBy = actorUserId;
    return this.toRunResponse(await this.runRepo.save(run));
  }

  @Transactional()
  async skipRun(runId: string, actorUserId: string): Promise<RecurringRunResponseDto> {
    const run = await this.runRepo.findOne({ where: { id: runId }, lock: { mode: 'pessimistic_write' } });
    if (!run) throw new NotFoundException('Không tìm thấy kỳ chi tiêu định kỳ');
    if (run.status !== 'PENDING') throw new BadRequestException('Kỳ chi tiêu này không còn ở trạng thái chờ xác nhận');
    const rule = await this.ruleRepo.findOneBy({ id: run.ruleId });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');
    await this.assertPayerOrOwner(rule, actorUserId);

    run.status = 'SKIPPED';
    run.confirmedBy = actorUserId;
    return this.toRunResponse(await this.runRepo.save(run));
  }

  async runDueRules(now: Date = new Date()): Promise<void> {
    if (this.scanInProgress) return;
    this.scanInProgress = true;
    try {
      const dueRules = await this.ruleRepo
        .createQueryBuilder('rule')
        .select('rule.id', 'id')
        .where('rule.isActive = :active', { active: true })
        .andWhere('rule.nextRunAt <= :now', { now })
        .orderBy('rule.nextRunAt', 'ASC')
        .take(MAX_DUE_RULES_PER_SCAN)
        .getRawMany<DueRuleId>();

      for (const { id } of dueRules) {
        try {
          await this.processDueRule(id, now);
        } catch (error) {
          this.logger.error(`Xử lý quy tắc định kỳ ${id} thất bại`, this.errorDetails(error));
        }
      }

      await this.dispatchPendingReminders();
    } finally {
      this.scanInProgress = false;
    }
  }

  private async dispatchPendingReminders(): Promise<void> {
    const pendingRuns = await this.runRepo.find({
      where: [
        { status: 'PENDING', notificationSentAt: IsNull() },
        { status: 'COMPLETED', notificationSentAt: IsNull() }
      ],
      order: { scheduledFor: 'ASC' },
      take: MAX_DUE_RULES_PER_SCAN
    });

    for (const run of pendingRuns) {
      try {
        await this.dispatchRunNotification(run.id);
      } catch (error) {
        this.logger.error(`Gửi thông báo cho kỳ ${run.id} thất bại`, this.errorDetails(error));
      }
    }
  }

  @Transactional()
  private async dispatchRunNotification(runId: string): Promise<void> {
    const run = await this.runRepo.findOne({
      where: { id: runId },
      lock: { mode: 'pessimistic_write' }
    });
    if (!run || !['PENDING', 'COMPLETED'].includes(run.status) || run.notificationSentAt) return;

    const rule = await this.ruleRepo.findOneBy({ id: run.ruleId });
    if (!rule) throw new Error(`Thiếu quy tắc ${run.ruleId} của kỳ định kỳ ${run.id}`);
    if (run.status === 'PENDING') {
      const payer = await this.memberRepo.findOneBy({ id: rule.payerMemberId });
      if (!payer || payer.leftAt !== null) return;
      const deliveredCount = await this.pushNotifications.sendToUser(payer.userId, {
        title: 'Chi tiêu định kỳ đến hạn',
        body: `${rule.title} đang chờ bạn xác nhận số tiền thực tế.`,
        data: {
          type: 'RECURRING_CONFIRMATION',
          recurringRunId: run.id,
          ruleId: rule.id,
          groupId: rule.groupId
        }
      });
      if (deliveredCount === 0) return;
    } else {
      const activeMembers = await this.groupsService.getActiveMembers(rule.groupId);
      const userIds = [...new Set(activeMembers.map((member) => member.userId))];
      await Promise.all(
        userIds.map((userId) =>
          this.pushNotifications.sendToUser(userId, {
            title: 'Khoản chi định kỳ đã được ghi nhận',
            body: `${rule.title} đã được thêm vào nhóm.`,
            data: {
              type: 'RECURRING_EXPENSE_CREATED',
              recurringRunId: run.id,
              ruleId: rule.id,
              groupId: rule.groupId
            }
          })
        )
      );
    }

    run.notificationSentAt = new Date();
    await this.runRepo.save(run);
  }

  @Transactional()
  private async processDueRule(ruleId: string, now: Date): Promise<void> {
    const rule = await this.ruleRepo.findOne({
      where: { id: ruleId, isActive: true },
      lock: { mode: 'pessimistic_write' }
    });
    if (!rule || rule.nextRunAt.getTime() > now.getTime()) return;
    if (!rule.defaultSplit) throw new Error(`Quy tắc ${rule.id} chưa có defaultSplit`);

    const occurrence = this.latestDueOccurrence(rule, now);
    const periodKey = occurrence.dueAt.toISOString();
    const run = await this.runRepo.save(
      this.runRepo.create({
        ruleId: rule.id,
        periodKey,
        scheduledFor: occurrence.dueAt,
        status: 'PENDING',
        expenseId: null,
        confirmedBy: null
      })
    );

    if (rule.requiresConfirmation) {
      this.logger.log(`Kỳ ${run.id} của quy tắc ${rule.id} đang chờ người phụ trách xác nhận`);
    } else {
      if (!rule.amount || parseMoney(rule.amount) <= 0n) {
        throw new Error(`Quy tắc tự động ${rule.id} thiếu số tiền hợp lệ`);
      }
      const expense = await this.createExpenseForRun(rule, run, rule.amount, rule.createdBy);
      run.status = 'COMPLETED';
      run.expenseId = expense.id;
      await this.runRepo.save(run);
    }

    rule.lastRunAt = occurrence.dueAt;
    rule.nextRunAt = occurrence.nextAt;
    await this.ruleRepo.save(rule);
  }

  private latestDueOccurrence(rule: RecurringRuleEntity, now: Date): DueOccurrence {
    // Catch-up policy: generate only the latest missed occurrence and skip older missed periods.
    const duration = rule.frequency === 'DAILY' ? 86_400_000 : rule.frequency === 'WEEKLY' ? 604_800_000 : null;
    if (duration !== null) {
      const steps = Math.floor((now.getTime() - rule.nextRunAt.getTime()) / duration);
      const dueAt = new Date(rule.nextRunAt.getTime() + steps * duration);
      return { dueAt, nextAt: new Date(dueAt.getTime() + duration) };
    }

    let dueAt = rule.nextRunAt;
    let nextAt = this.nextOccurrence(dueAt, rule.frequency, rule.scheduleDay, rule.scheduleMonth);
    while (nextAt.getTime() <= now.getTime()) {
      dueAt = nextAt;
      nextAt = this.nextOccurrence(dueAt, rule.frequency, rule.scheduleDay, rule.scheduleMonth);
    }
    return { dueAt, nextAt };
  }

  private nextOccurrence(from: Date, frequency: RecurringFrequency, scheduleDay: number, scheduleMonth: number): Date {
    if (frequency === 'DAILY') return new Date(from.getTime() + 86_400_000);
    if (frequency === 'WEEKLY') return new Date(from.getTime() + 604_800_000);

    const [localYear, localMonth] = this.vietnamDateParts(from);
    const targetYear = frequency === 'YEARLY' ? localYear + 1 : localYear + Number(localMonth === 12);
    const targetMonth = frequency === 'YEARLY' ? scheduleMonth : localMonth === 12 ? 1 : localMonth + 1;
    const daysInTargetMonth = new Date(Date.UTC(targetYear, targetMonth, 0)).getUTCDate();
    const day = Math.min(scheduleDay, daysInTargetMonth);
    const [localHour, localMinute, localSecond] = this.vietnamTimeParts(from);

    return new Date(
      Date.UTC(targetYear, targetMonth - 1, day, localHour - 7, localMinute, localSecond, from.getUTCMilliseconds())
    );
  }

  private async createExpenseForRun(
    rule: RecurringRuleEntity,
    run: RecurringRunEntity,
    amount: string,
    actorUserId: string
  ): Promise<{ id: string }> {
    if (!rule.defaultSplit) throw new Error(`Quy tắc ${rule.id} chưa có defaultSplit`);
    const expenseDto: CreateExpenseDto = {
      title: rule.title,
      amount,
      paidByMemberId: rule.payerMemberId,
      spentAt: run.scheduledFor.toISOString(),
      category: rule.categoryId,
      split: rule.defaultSplit
    };
    const created = await this.expensesService.createExpenseOnce(
      rule.groupId,
      actorUserId,
      expenseDto,
      `recurring:${rule.id}:${run.periodKey}`
    );
    return created;
  }

  private async assertOwner(groupId: string, userId: string): Promise<GroupMemberEntity> {
    const membership = await this.groupsService.getMembership(groupId, userId);
    if (!membership) throw new ForbiddenException('Bạn không phải thành viên đang hoạt động của nhóm');
    if (membership.role !== GroupMemberRole.OWNER) {
      throw new ForbiddenException('Chỉ chủ nhóm mới quản lý được quy tắc chi tiêu định kỳ');
    }
    return membership;
  }

  private async assertPayer(rule: RecurringRuleEntity, userId: string): Promise<void> {
    const payer = await this.memberRepo.findOneBy({ id: rule.payerMemberId });
    if (!payer || payer.userId !== userId || payer.leftAt !== null) {
      throw new ForbiddenException('Chỉ người phụ trách đang hoạt động mới xác nhận kỳ chi tiêu này');
    }
  }

  private async assertPayerOrOwner(rule: RecurringRuleEntity, userId: string): Promise<void> {
    const payer = await this.memberRepo.findOneBy({ id: rule.payerMemberId });
    if (payer?.userId === userId && payer.leftAt === null) return;
    await this.assertOwner(rule.groupId, userId);
  }

  private splitMemberIds(split: CreateRecurringRuleDto['defaultSplit']): string[] {
    const kind = split.kind;
    switch (kind) {
      case SplitTypeDto.EQUAL:
        return split.participants ?? [];
      case SplitTypeDto.EXACT:
        return Object.keys(split.amounts ?? {});
      case SplitTypeDto.PERCENTAGE:
        return Object.keys(split.percents ?? {});
      case SplitTypeDto.SHARE:
        return Object.keys(split.shares ?? {});
    }
  }

  private vietnamDateParts(date: Date): [number, number, number] {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: VIETNAM_TIME_ZONE,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit'
    }).formatToParts(date);
    const fields = new Map(parts.map((part) => [part.type, part.value]));
    const year = fields.get('year');
    const month = fields.get('month');
    const day = fields.get('day');
    if (!year || !month || !day) throw new Error('Không thể xác định ngày theo múi giờ Việt Nam');
    return [Number(year), Number(month), Number(day)];
  }

  private vietnamTimeParts(date: Date): [number, number, number] {
    const parts = new Intl.DateTimeFormat('en-GB', {
      timeZone: VIETNAM_TIME_ZONE,
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hourCycle: 'h23'
    }).formatToParts(date);
    const fields = new Map(parts.map((part) => [part.type, part.value]));
    const hour = fields.get('hour');
    const minute = fields.get('minute');
    const second = fields.get('second');
    if (!hour || !minute || !second) throw new Error('Không thể xác định giờ theo múi giờ Việt Nam');
    return [Number(hour), Number(minute), Number(second)];
  }

  private toRuleResponse(rule: RecurringRuleEntity): RecurringRuleResponseDto {
    return {
      id: rule.id,
      groupId: rule.groupId,
      title: rule.title,
      categoryId: rule.categoryId,
      cadence: rule.frequency,
      amount: rule.amount,
      defaultSplit: rule.defaultSplit,
      paidByMemberId: rule.payerMemberId,
      requiresConfirmation: rule.requiresConfirmation,
      isActive: rule.isActive,
      nextRunAt: rule.nextRunAt
    };
  }

  private toRunResponse(run: RecurringRunEntity): RecurringRunResponseDto {
    return {
      id: run.id,
      ruleId: run.ruleId,
      periodKey: run.periodKey,
      scheduledFor: run.scheduledFor,
      status: run.status,
      expenseId: run.expenseId
    };
  }

  private errorDetails(error: unknown): string {
    return error instanceof Error ? (error.stack ?? error.message) : (JSON.stringify(error) ?? 'Lỗi không xác định');
  }
}
