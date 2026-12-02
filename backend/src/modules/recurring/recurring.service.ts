import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleInit
} from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { parseMoney } from 'src/common/money';
import { CreateExpenseDto, CreateExpenseSplitDto, SplitTypeDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { DebtRemindersService } from './debt-reminders.service';
import {
  ConfirmRecurringRunDto,
  CreateRecurringRuleDto,
  PendingRecurringRunResponseDto,
  RecurringRuleResponseDto,
  RecurringRunResponseDto,
  UpdateRecurringRuleDto
} from './dto/recurring.dto';
import { RecurringRuleEntity, RecurringFrequency } from './entities/recurring-rule.entity';
import { RecurringRunEntity } from './entities/recurring-run.entity';
import { vietnamDateKey, vietnamDateParts, vietnamTimeParts } from './vietnam-time';

const MAX_DUE_RULES_PER_SCAN = 100;
const RUN_HISTORY_LIMIT = 50;
const OFFSET_SUFFIX = /(?:Z|[+-]\d{2}:\d{2})$/i;
const EXPENSE_ONLY_FIELDS = ['category', 'amount', 'paidByMemberId', 'defaultSplit', 'requiresConfirmation'] as const;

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
    private readonly notificationsService: NotificationsService,
    private readonly debtReminders: DebtRemindersService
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
    const kind = dto.kind ?? 'EXPENSE';
    const nextRunAt = this.parseNextRunAt(dto.nextRunAt);
    const rule = this.ruleRepo.create({
      groupId,
      kind,
      title: dto.title.trim(),
      frequency: dto.cadence,
      nextRunAt,
      ...this.schedulePartsOf(nextRunAt),
      endsOn: dto.endsOn ?? null,
      categoryId: null,
      amount: null,
      defaultSplit: null,
      defaultSplitType: null,
      payerMemberId: null,
      requiresConfirmation: true,
      isActive: true,
      pausedAt: null,
      pauseReason: null,
      lastRunAt: null,
      createdBy: actorUserId
    });
    if (kind === 'EXPENSE') this.applyExpenseFields(rule, dto);
    else this.assertNoExpenseFields(dto);
    await this.validateRule(rule);
    return this.toRuleResponse(await this.ruleRepo.save(rule));
  }

  private parseNextRunAt(value: string): Date {
    const date = new Date(value);
    if (!OFFSET_SUFFIX.test(value) || !Number.isFinite(date.getTime())) {
      throw new BadRequestException('nextRunAt phải là thời điểm ISO 8601 có múi giờ');
    }
    if (date.getTime() <= Date.now()) {
      throw new BadRequestException('Thời điểm chạy phải sau thời điểm hiện tại');
    }
    return date;
  }

  private schedulePartsOf(at: Date): { scheduleDay: number; scheduleMonth: number } {
    const [, scheduleMonth, scheduleDay] = vietnamDateParts(at);
    return { scheduleDay, scheduleMonth };
  }

  /** Chép các trường khoản chi có mặt trong dto vào quy tắc. `undefined` = không đổi; `null` ở category = xoá danh mục. */
  private applyExpenseFields(rule: RecurringRuleEntity, dto: UpdateRecurringRuleDto): void {
    if (dto.category !== undefined) rule.categoryId = dto.category ?? null;
    if (dto.amount !== undefined) rule.amount = dto.amount ?? null;
    if (dto.paidByMemberId !== undefined) rule.payerMemberId = dto.paidByMemberId;
    if (dto.defaultSplit !== undefined) {
      rule.defaultSplit = dto.defaultSplit;
      rule.defaultSplitType = dto.defaultSplit?.kind ?? null;
    }
    if (dto.requiresConfirmation !== undefined) rule.requiresConfirmation = dto.requiresConfirmation;
  }

  private assertNoExpenseFields(dto: UpdateRecurringRuleDto): void {
    const sent = EXPENSE_ONLY_FIELDS.filter((field) => dto[field] !== undefined && dto[field] !== null);
    if (sent.length > 0) {
      throw new BadRequestException(`Lịch nhắc nợ không nhận các trường: ${sent.join(', ')}`);
    }
  }

  /** Kiểm toàn bộ cấu hình sau khi tạo/sửa — một chỗ cho cả createRule, updateRule, resumeRule. */
  private async validateRule(rule: RecurringRuleEntity): Promise<void> {
    if (rule.endsOn && rule.endsOn < vietnamDateKey(rule.nextRunAt)) {
      throw new BadRequestException('Ngày kết thúc phải từ lần chạy kế tiếp trở đi');
    }
    if (rule.kind === 'DEBT_REMINDER') {
      if (rule.frequency === 'DAILY') throw new BadRequestException('Lịch nhắc nợ không được chạy hằng ngày');
      return;
    }

    if (!rule.payerMemberId || !rule.defaultSplit) {
      throw new BadRequestException('Quy tắc chi định kỳ cần người phụ trách và cách chia');
    }
    if (!rule.requiresConfirmation && !rule.amount) {
      throw new BadRequestException('Quy tắc tự động cần có amount cố định');
    }
    if (rule.amount && parseMoney(rule.amount) <= 0n) {
      throw new BadRequestException('Số tiền của quy tắc phải lớn hơn 0');
    }
    if (rule.defaultSplit.kind === SplitTypeDto.EXACT) {
      if (rule.requiresConfirmation) {
        throw new BadRequestException('Khoản cần xác nhận số tiền không chia theo số tiền cố định được');
      }
      const sum = Object.values(rule.defaultSplit.amounts ?? {}).reduce(
        (total: bigint, value: string) => total + parseMoney(value),
        0n
      );
      if (sum !== parseMoney(rule.amount)) {
        throw new BadRequestException('Tổng các phần chia phải bằng số tiền của quy tắc');
      }
    }
    // Cùng luật với khoản chi thường (tổng % = 100, không trùng người…). Khoản cần xác nhận chưa có số tiền
    // nên kiểm với số tạm — chỉ cần biết cách chia tính được.
    this.expensesService.assertSplitValid(rule.amount ?? '100', rule.payerMemberId, rule.defaultSplit);

    await this.assertMembersActive(rule);
    if (rule.categoryId) {
      const category = await this.categoryRepo.findOneBy({ id: rule.categoryId, groupId: rule.groupId });
      if (!category) throw new BadRequestException('Danh mục không thuộc nhóm này');
    }
  }

  /** Người trả và mọi thành viên trong cách chia phải còn hoạt động — dùng lúc lưu quy tắc và lúc đến hạn. */
  private async assertMembersActive(rule: RecurringRuleEntity): Promise<void> {
    if (!rule.payerMemberId || !rule.defaultSplit) return;
    const activeIds = new Set((await this.groupsService.getActiveMembers(rule.groupId)).map((m) => m.id));
    if (!activeIds.has(rule.payerMemberId)) {
      throw new BadRequestException('Người trả tiền phải là thành viên đang hoạt động của nhóm');
    }
    for (const memberId of this.splitMemberIds(rule.defaultSplit)) {
      if (!activeIds.has(memberId)) {
        // Câu này thành lý do tạm dừng và được push cho chủ nhóm — không đưa id thô vào.
        throw new BadRequestException('Có thành viên trong cách chia đã rời nhóm — hãy sửa cách chia của lịch');
      }
    }
  }

  async listRules(groupId: string): Promise<RecurringRuleResponseDto[]> {
    const rules = await this.ruleRepo.find({ where: { groupId, isActive: true }, order: { nextRunAt: 'ASC' } });
    return rules.map((rule) => this.toRuleResponse(rule));
  }

  /** Khoá dòng quy tắc trước mọi thao tác ghi của chủ nhóm — cron có thể đang dời next_run_at cùng lúc. */
  private async lockRuleForOwner(ruleId: string, userId: string): Promise<RecurringRuleEntity> {
    const rule = await this.ruleRepo.findOne({
      where: { id: ruleId, isActive: true },
      lock: { mode: 'pessimistic_write' }
    });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');
    await this.assertOwner(rule.groupId, userId);
    return rule;
  }

  @Transactional()
  async updateRule(
    ruleId: string,
    actorUserId: string,
    dto: UpdateRecurringRuleDto
  ): Promise<RecurringRuleResponseDto> {
    const rule = await this.lockRuleForOwner(ruleId, actorUserId);
    await this.groupsService.assertGroupWritable(rule.groupId);
    if (dto.title !== undefined) rule.title = dto.title.trim();
    if (dto.cadence !== undefined && dto.cadence !== rule.frequency) {
      rule.frequency = dto.cadence;
      // Ngày/tháng gốc cũ thuộc nhịp cũ (vd. ngày tạo của lịch hằng ngày) — neo lại theo kỳ kế tiếp đang hiện.
      Object.assign(rule, this.schedulePartsOf(rule.nextRunAt));
    }
    if (dto.nextRunAt !== undefined) {
      rule.nextRunAt = this.parseNextRunAt(dto.nextRunAt);
      Object.assign(rule, this.schedulePartsOf(rule.nextRunAt));
    }
    if (dto.endsOn !== undefined) rule.endsOn = dto.endsOn ?? null;
    if (rule.kind === 'EXPENSE') this.applyExpenseFields(rule, dto);
    else this.assertNoExpenseFields(dto);
    await this.validateRule(rule);
    return this.toRuleResponse(await this.ruleRepo.save(rule));
  }

  @Transactional()
  async pauseRule(ruleId: string, actorUserId: string): Promise<RecurringRuleResponseDto> {
    const rule = await this.lockRuleForOwner(ruleId, actorUserId);
    if (!rule.pausedAt) {
      rule.pausedAt = new Date();
      rule.pauseReason = null;
      await this.ruleRepo.save(rule);
    }
    return this.toRuleResponse(rule);
  }

  /** Không bù kỳ lỡ: next_run_at đã qua thì nhảy tới kỳ đầu tiên sau `now`, giữ ngày/giờ gốc. */
  @Transactional()
  async resumeRule(ruleId: string, actorUserId: string, now: Date = new Date()): Promise<RecurringRuleResponseDto> {
    const rule = await this.lockRuleForOwner(ruleId, actorUserId);
    if (!rule.pausedAt) return this.toRuleResponse(rule);
    await this.groupsService.assertGroupWritable(rule.groupId);

    if (rule.nextRunAt.getTime() <= now.getTime()) {
      rule.nextRunAt = this.latestDueOccurrence(rule, now).nextAt;
    }
    // Kiểm trước validateRule — nếu không, validateRule báo nhầm "Ngày kết thúc phải từ lần chạy kế tiếp trở đi".
    if (this.isPastEnd(rule, rule.nextRunAt)) {
      throw new BadRequestException('Lịch đã quá ngày kết thúc, hãy sửa ngày kết thúc trước khi chạy lại');
    }
    await this.validateRule(rule);
    rule.pausedAt = null;
    rule.pauseReason = null;
    return this.toRuleResponse(await this.ruleRepo.save(rule));
  }

  /**
   * Ngừng hẳn và skip các kỳ chờ (Đ-5). Thứ tự khoá: quy tắc → kỳ. /confirm và /skip chỉ khoá kỳ, không khoá quy tắc,
   * nên không có vòng khoá ngược. Ở READ COMMITTED, UPDATE dưới đây chờ /confirm đang chạy commit rồi đánh giá lại
   * WHERE — kỳ vừa COMPLETED không bị skip nhầm.
   */
  @Transactional()
  async deleteRule(ruleId: string, actorUserId: string): Promise<void> {
    const rule = await this.ruleRepo.findOne({ where: { id: ruleId }, lock: { mode: 'pessimistic_write' } });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');
    await this.assertOwner(rule.groupId, actorUserId);
    if (!rule.isActive) return;
    rule.isActive = false;
    await this.ruleRepo.save(rule);
    await this.runRepo.update({ ruleId: rule.id, status: 'PENDING' }, { status: 'SKIPPED', confirmedBy: actorUserId });
  }

  async listRuns(ruleId: string, userId: string): Promise<RecurringRunResponseDto[]> {
    const rule = await this.ruleRepo.findOneBy({ id: ruleId });
    if (!rule || !(await this.groupsService.getMembership(rule.groupId, userId))) {
      throw new NotFoundException('Không tìm thấy quy tắc chi tiêu định kỳ');
    }
    const runs = await this.runRepo.find({
      where: { ruleId },
      order: { scheduledFor: 'DESC' },
      take: RUN_HISTORY_LIMIT
    });
    return runs.map((run) => this.toRunResponse(run));
  }

  /** Lọc ngay trong SQL theo người phụ trách đang hoạt động (Đ-6) — không đọc kỳ chờ của cả hệ thống. */
  async listPendingRuns(userId: string): Promise<PendingRecurringRunResponseDto[]> {
    const rows = await this.runRepo
      .createQueryBuilder('run')
      .innerJoin(RecurringRuleEntity, 'rule', 'rule.id = run.ruleId')
      .innerJoin(GroupMemberEntity, 'payer', 'payer.id = rule.payerMemberId')
      .select('run.id', 'id')
      .addSelect('rule.id', 'ruleId')
      .addSelect('rule.groupId', 'groupId')
      .addSelect('rule.title', 'title')
      .addSelect('rule.amount', 'amount')
      .addSelect('run.periodKey', 'periodKey')
      .addSelect('run.scheduledFor', 'scheduledFor')
      .where('run.status = :status', { status: 'PENDING' })
      .andWhere('rule.isActive = true')
      .andWhere('payer.userId = :userId', { userId })
      .andWhere('payer.leftAt IS NULL')
      .orderBy('run.scheduledFor', 'ASC')
      .getRawMany<Omit<PendingRecurringRunResponseDto, 'status'>>();
    return rows.map((row) => ({ ...row, status: 'PENDING' as const }));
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
        .andWhere('rule.pausedAt IS NULL')
        .andWhere('rule.nextRunAt <= :now', { now })
        .orderBy('rule.nextRunAt', 'ASC')
        .take(MAX_DUE_RULES_PER_SCAN)
        .getRawMany<DueRuleId>();

      for (const { id } of dueRules) {
        await this.runRule(id, now);
      }

      await this.dispatchPendingReminders();
    } finally {
      this.scanInProgress = false;
    }
  }

  private async dispatchPendingReminders(): Promise<void> {
    // Kỳ COMPLETED không cần nhắc: createExpenseOnce đã phát EXPENSE_CREATED / EXPENSE_PAID_BY_YOU.
    const pendingRuns = await this.runRepo.find({
      where: { status: 'PENDING', notificationSentAt: IsNull() },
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

  /**
   * Đánh dấu đã nhắc rồi giao cho cổng thông báo (QĐ-14): tin vào hộp thư dù người trả chưa có thiết bị,
   * push đi sau commit nên không giữ khoá dòng trong lúc chờ FCM. Người trả đã rời nhóm thì đánh dấu
   * luôn mà không gửi — để lượt quét sau không nhặt lại mãi.
   */
  @Transactional()
  private async dispatchRunNotification(runId: string): Promise<void> {
    const run = await this.runRepo.findOne({
      where: { id: runId },
      lock: { mode: 'pessimistic_write' }
    });
    if (!run || run.status !== 'PENDING' || run.notificationSentAt) return;

    const rule = await this.ruleRepo.findOneBy({ id: run.ruleId });
    if (!rule) throw new Error(`Thiếu quy tắc ${run.ruleId} của kỳ định kỳ ${run.id}`);
    const payer = await this.memberRepo.findOneBy({ id: rule.payerMemberId });

    run.notificationSentAt = new Date();
    await this.runRepo.save(run);

    if (!payer || payer.leftAt !== null) return;
    this.notificationsService.notifyAfterCommit(() =>
      Promise.resolve([
        {
          type: 'RECURRING_EXPENSE_DUE' as const,
          recipientIds: [payer.userId],
          title: 'Chi tiêu định kỳ đến hạn',
          body: `${rule.title} đang chờ bạn xác nhận số tiền thực tế.`,
          data: { type: 'RECURRING_EXPENSE_DUE', groupId: rule.groupId, recurringRunId: run.id }
        }
      ])
    );
  }

  /**
   * Chạy một quy tắc đến hạn. Lỗi nghiệp vụ (HttpException 4xx: thành viên rời nhóm, nhóm lưu trữ, sai cách chia…)
   * thì tự tạm dừng và báo chủ nhóm — quy tắc rời khỏi tập quét, hết cảnh lỗi lại mỗi phút (Đ-1). Lỗi kỹ thuật
   * thì chỉ ghi log, phút sau thử lại. Không bao giờ ném ra ngoài.
   */
  async runRule(ruleId: string, now: Date): Promise<void> {
    try {
      await this.processDueRule(ruleId, now);
    } catch (error) {
      if (!this.isBusinessError(error)) {
        this.logger.error(`Xử lý quy tắc định kỳ ${ruleId} thất bại`, this.errorDetails(error));
        return;
      }
      try {
        await this.pauseAfterFailure(ruleId, error.message);
      } catch (pauseError) {
        this.logger.error(`Tạm dừng quy tắc định kỳ ${ruleId} thất bại`, this.errorDetails(pauseError));
      }
    }
  }

  private isBusinessError(error: unknown): error is HttpException {
    return error instanceof HttpException && error.getStatus() < 500;
  }

  private isPastEnd(rule: RecurringRuleEntity, at: Date): boolean {
    return !!rule.endsOn && vietnamDateKey(at) > rule.endsOn;
  }

  /**
   * Giao dịch MỚI sau khi giao dịch của processDueRule đã rollback. Khoá lại quy tắc và kiểm lại trạng thái:
   * chủ nhóm có thể vừa ngừng/tạm dừng trong khoảng hở giữa hai giao dịch (spec B4, "Khoá và giao dịch" ý 3).
   */
  @Transactional()
  private async pauseAfterFailure(ruleId: string, reason: string): Promise<void> {
    const rule = await this.ruleRepo.findOne({ where: { id: ruleId }, lock: { mode: 'pessimistic_write' } });
    if (!rule || !rule.isActive || rule.pausedAt) return;

    rule.pausedAt = new Date();
    rule.pauseReason = reason.slice(0, 200);
    await this.ruleRepo.save(rule);
    this.logger.warn(`Tự tạm dừng quy tắc định kỳ ${rule.id}: ${rule.pauseReason}`);

    this.notificationsService.notifyAfterCommit(async () => {
      const owners = (await this.groupsService.getActiveMembers(rule.groupId)).filter(
        (member) => member.role === GroupMemberRole.OWNER
      );
      if (owners.length === 0) return [];
      return [
        {
          type: 'RECURRING_RULE_PAUSED' as const,
          recipientIds: owners.map((member) => member.userId),
          title: 'Lịch định kỳ đã tạm dừng',
          body: `${rule.title}: ${rule.pauseReason}. Vào sửa lịch rồi chạy lại.`,
          data: { type: 'RECURRING_RULE_PAUSED', groupId: rule.groupId, recurringRuleId: rule.id }
        }
      ];
    });
  }

  @Transactional()
  private async processDueRule(ruleId: string, now: Date): Promise<void> {
    const rule = await this.ruleRepo.findOne({
      where: { id: ruleId, isActive: true, pausedAt: IsNull() },
      lock: { mode: 'pessimistic_write' }
    });
    if (!rule || rule.nextRunAt.getTime() > now.getTime()) return;

    const occurrence = this.latestDueOccurrence(rule, now);
    // Máy chủ tắt qua ngày kết thúc: kỳ gần nhất (chính sách bù kỳ) đã vượt ends_on → ngừng, không sinh kỳ.
    if (this.isPastEnd(rule, occurrence.dueAt)) {
      rule.isActive = false;
      await this.ruleRepo.save(rule);
      return;
    }
    await this.groupsService.assertGroupWritable(rule.groupId);

    const periodKey = occurrence.dueAt.toISOString();
    if (rule.kind === 'DEBT_REMINDER') {
      // Kỳ COMPLETED không có expense_id — chỉ để màn lịch sử hiện "đã chạy ngày …".
      await this.runRepo.save(
        this.runRepo.create({
          ruleId: rule.id,
          periodKey,
          scheduledFor: occurrence.dueAt,
          status: 'COMPLETED',
          expenseId: null,
          confirmedBy: null
        })
      );
      await this.debtReminders.sendDebtReminders(rule.groupId, now);
    } else {
      if (!rule.defaultSplit) throw new Error(`Quy tắc ${rule.id} chưa có defaultSplit`);
      // Cả khoản cố định lẫn khoản cần xác nhận: người rời nhóm thì không sinh kỳ, quy tắc tự tạm dừng (runRule bắt lỗi 4xx).
      await this.assertMembersActive(rule);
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
        // Actor = người phụ trách (spec B5, Đ-3): người đó sửa/xoá được khoản chi, chủ nhóm nhận EXPENSE_CREATED.
        const payer = await this.memberRepo.findOneBy({ id: rule.payerMemberId });
        if (!payer) throw new Error(`Không tìm thấy người phụ trách ${rule.payerMemberId} của quy tắc ${rule.id}`);
        const expense = await this.createExpenseForRun(rule, run, rule.amount, payer.userId);
        run.status = 'COMPLETED';
        run.expenseId = expense.id;
        await this.runRepo.save(run);
        // Người phụ trách là actor nên notifyExpenseCreated bỏ qua họ — nhưng họ không bấm gì, phải được báo.
        const amount = rule.amount;
        this.notificationsService.notifyAfterCommit(() =>
          Promise.resolve([
            {
              type: 'EXPENSE_PAID_BY_YOU' as const,
              recipientIds: [payer.userId],
              title: 'Lịch định kỳ đã ghi khoản chi',
              body: `${rule.title} · ${formatVnd(amount)}`,
              data: { type: 'EXPENSE_CREATED', groupId: rule.groupId, expenseId: expense.id }
            }
          ])
        );
      }
    }

    rule.lastRunAt = occurrence.dueAt;
    rule.nextRunAt = occurrence.nextAt;
    if (this.isPastEnd(rule, occurrence.nextAt)) rule.isActive = false;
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

    const [localYear, localMonth] = vietnamDateParts(from);
    const targetYear = frequency === 'YEARLY' ? localYear + 1 : localYear + Number(localMonth === 12);
    const targetMonth = frequency === 'YEARLY' ? scheduleMonth : localMonth === 12 ? 1 : localMonth + 1;
    const daysInTargetMonth = new Date(Date.UTC(targetYear, targetMonth, 0)).getUTCDate();
    const day = Math.min(scheduleDay, daysInTargetMonth);
    const [localHour, localMinute, localSecond] = vietnamTimeParts(from);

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

  private splitMemberIds(split: CreateExpenseSplitDto): string[] {
    const kind = split.kind;
    switch (kind) {
      case SplitTypeDto.EQUAL:
        return split.participants ?? [];
      case SplitTypeDto.EXACT:
        return Object.keys(split.amounts ?? {});
      case SplitTypeDto.PERCENTAGE:
        return Object.keys(split.percents ?? {});
    }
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
      nextRunAt: rule.nextRunAt,
      kind: rule.kind,
      endsOn: rule.endsOn,
      pausedAt: rule.pausedAt,
      pauseReason: rule.pauseReason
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
