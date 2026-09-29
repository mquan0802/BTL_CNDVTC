import { HttpStatus, Injectable, NotFoundException, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, DataSource, EntityManager, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { computeShares, parseMoney, formatMoney, SplitInput, MoneyString } from 'src/common/money';
import { GroupsService } from 'src/modules/groups/groups.service';
import { ExpenseErrorCode } from './constants/expense-error-code.constant';
import {
  CreateAdjustmentDto,
  CreateExpenseDto,
  CreateExpenseSplitDto,
  ExpenseResponseDto,
  SplitTypeDto,
  UpdateExpenseDto
} from './dto/expense.dto';
import { ExpenseEntity, ExpenseStatus } from './entities/expense.entity';
import { ExpenseShareEntity } from './entities/expense-share.entity';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';

export interface ExpenseForBalance {
  id: string;
  groupId: string;
  paidByMemberId: string;
  amount: MoneyString;
  status: ExpenseStatus;
  shares: { groupMemberId: string; amount: MoneyString }[];
}

interface ListCursor {
  spentAt: string;
  id: string;
}

@Injectable()
export class ExpensesService {
  private readonly logger = new Logger(ExpensesService.name);

  constructor(
    @InjectRepository(ExpenseEntity) private readonly expenseRepo: Repository<ExpenseEntity>,
    @InjectRepository(ExpenseShareEntity) private readonly shareRepo: Repository<ExpenseShareEntity>,
    @InjectRepository(LedgerEntryEntity) private readonly ledgerRepo: Repository<LedgerEntryEntity>,
    private readonly dataSource: DataSource,
    private readonly groupsService: GroupsService
  ) {}

  @Transactional()
  async createExpense(groupId: string, actorUserId: string, dto: CreateExpenseDto): Promise<ExpenseResponseDto> {
    await this.groupsService.assertGroupWritable(groupId);

    const activeMembers = await this.groupsService.getActiveMembers(groupId);
    const memberIds = new Set(activeMembers.map((m) => m.id));
    const memberByUserId = new Map(activeMembers.map((m) => [m.userId, m]));

    if (!memberIds.has(dto.paidByMemberId)) {
      throw new BusinessException(
        ExpenseErrorCode.INVALID_PAID_BY,
        'paidByMemberId không thuộc nhóm này hoặc người dùng đã rời nhóm'
      );
    }

    const actorMembership = memberByUserId.get(actorUserId);
    if (!actorMembership) {
      throw new BusinessException(
        'NOT_MEMBER',
        'Bạn không phải thành viên đang hoạt động của nhóm này',
        HttpStatus.FORBIDDEN
      );
    }

    const splitInput = this.dtoToSplitInput(dto.split, dto.paidByMemberId);
    this.validateSplitMembers(splitInput, memberIds);

    const amountBig = parseMoney(dto.amount);
    if (amountBig === 0n) {
      throw new BusinessException(ExpenseErrorCode.INVALID_AMOUNT, 'Số tiền khoản chi phải lớn hơn 0');
    }

    const computedShares = computeShares(dto.amount, dto.paidByMemberId, splitInput);

    const splitType = this.splitKindToSplitType(dto.split.kind);
    const spentAt = new Date(dto.spentAt);

    const expense = this.expenseRepo.create({
      groupId,
      title: dto.description,
      description: dto.description,
      categoryId: dto.category ?? null,
      paidByMemberId: dto.paidByMemberId,
      createdBy: actorUserId,
      amount: dto.amount,
      splitType,
      receiptUrl: dto.receiptUrl ?? null,
      status: 'ACTIVE',
      version: 1,
      adjustsExpenseId: null,
      adjustmentReason: null,
      spentAt
    });
    const savedExpense = await this.expenseRepo.save(expense);

    const shareEntities = Object.entries(computedShares).map(([groupIdMember, amt]) =>
      this.shareRepo.create({
        expenseId: savedExpense.id,
        groupMemberId: groupIdMember,
        amount: amt
      })
    );
    await this.shareRepo.save(shareEntities);

    const afterData = this.expenseToLedgerData(savedExpense, shareEntities);
    await this.ledgerRepo.save(
      this.ledgerRepo.create({
        groupId,
        actorUserId,
        action: 'EXPENSE_CREATED',
        targetType: 'EXPENSE',
        targetId: savedExpense.id,
        beforeData: null,
        afterData
      })
    );

    this.dispatchNotificationAsync({
      type: 'EXPENSE_CREATED',
      groupId,
      expenseId: savedExpense.id,
      paidByMemberId: dto.paidByMemberId,
      createdByUserId: actorUserId,
      amount: dto.amount
    });

    return this.toResponse(savedExpense, shareEntities, []);
  }

  async listExpenses(
    groupId: string,
    limitRaw: string | undefined,
    cursorRaw: string | undefined
  ): Promise<{ items: ExpenseResponseDto[]; nextCursor: string | null }> {
    const limit = limitRaw ? Math.max(1, Math.min(100, Number(limitRaw))) : 20;
    if (!Number.isInteger(limit)) {
      throw new BusinessException('INVALID_LIMIT', 'limit phải là số nguyên');
    }

    const qb = this.expenseRepo
      .createQueryBuilder('e')
      .leftJoinAndSelect('e.shares', 'shares')
      .where('e.group_id = :groupId', { groupId })
      .orderBy('e.spent_at', 'DESC')
      .addOrderBy('e.id', 'DESC')
      .take(limit + 1);

    if (cursorRaw) {
      try {
        const cursor = JSON.parse(Buffer.from(cursorRaw, 'base64url').toString('utf8')) as ListCursor;
        qb.andWhere(
          new Brackets((q) => {
            q.where('e.spent_at < :spentAt', { spentAt: new Date(cursor.spentAt) }).orWhere(
              new Brackets((qq) => {
                qq.where('e.spent_at = :spentAtEq', { spentAtEq: new Date(cursor.spentAt) }).andWhere('e.id < :id', {
                  id: cursor.id
                });
              })
            );
          })
        );
      } catch {
        throw new BusinessException('INVALID_CURSOR', 'cursor không hợp lệ');
      }
    }

    const rows = await qb.getMany();
    const hasMore = rows.length > limit;
    const items = hasMore ? rows.slice(0, limit) : rows;

    let nextCursor: string | null = null;
    if (hasMore) {
      const last = items[items.length - 1];
      const cursorObj: ListCursor = { spentAt: last.spentAt.toISOString(), id: last.id };
      nextCursor = Buffer.from(JSON.stringify(cursorObj), 'utf8').toString('base64url');
    }

    const responseItems = items.map((e) => this.toResponse(e, e.shares ?? [], []));

    return { items: responseItems, nextCursor };
  }

  async getExpenseDetail(expenseId: string): Promise<ExpenseResponseDto> {
    const expense = await this.expenseRepo.findOne({
      where: { id: expenseId },
      relations: ['shares']
    });
    if (!expense) {
      throw new NotFoundException('Không tìm thấy khoản chi');
    }

    const adjustments: ExpenseEntity[] = [];
    if (expense.status === 'LOCKED' || expense.status === 'ACTIVE') {
      const related = await this.expenseRepo.find({
        where: { adjustsExpenseId: expense.id },
        relations: ['shares'],
        order: { createdAt: 'ASC' }
      });
      adjustments.push(...related);
    }

    const adjustmentResponses = adjustments.map((a) => {
      const resp = this.toResponse(a, a.shares ?? [], []);
      return {
        id: resp.id,
        amount: resp.amount,
        description: resp.description,
        adjustment: resp.adjustment,
        status: resp.status,
        createdAt: resp.createdAt
      };
    });

    const response = this.toResponse(expense, expense.shares ?? [], adjustmentResponses);
    return response;
  }

  @Transactional()
  async updateExpense(expenseId: string, actorUserId: string, dto: UpdateExpenseDto): Promise<ExpenseResponseDto> {
    const expense = await this.expenseRepo.findOne({
      where: { id: expenseId },
      relations: ['shares']
    });
    if (!expense) {
      throw new NotFoundException('Không tìm thấy khoản chi');
    }

    if (expense.status === 'LOCKED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_LOCKED,
        'Khoản chi đã bị khóa — bạn không thể sửa trực tiếp. Hãy tạo khoản chi điều chỉnh thay thế.',
        HttpStatus.BAD_REQUEST
      );
    }
    if (expense.status === 'DELETED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_DELETED,
        'Khoản chi đã bị xóa — không thể sửa',
        HttpStatus.BAD_REQUEST
      );
    }

    if (expense.createdBy !== actorUserId) {
      throw new BusinessException(
        ExpenseErrorCode.NOT_CREATOR,
        'Chỉ người nhập liệu mới sửa được khoản chi này',
        HttpStatus.FORBIDDEN
      );
    }

    if (expense.version !== dto.version) {
      throw new BusinessException(
        ExpenseErrorCode.VERSION_CONFLICT,
        'khoản chi vừa được người khác thay đổi, hãy xem lại',
        HttpStatus.CONFLICT
      );
    }

    await this.groupsService.assertGroupWritable(expense.groupId);

    const beforeData = this.expenseToLedgerData(expense, expense.shares ?? []);

    const groupId = expense.groupId;
    const activeMembers = await this.groupsService.getActiveMembers(groupId);
    const memberIds = new Set(activeMembers.map((m) => m.id));

    if (dto.description !== undefined) {
      expense.title = dto.description;
      expense.description = dto.description;
    }

    if (dto.paidByMemberId !== undefined) {
      if (!memberIds.has(dto.paidByMemberId)) {
        throw new BusinessException(
          ExpenseErrorCode.INVALID_PAID_BY,
          'paidByMemberId mới không thuộc nhóm này hoặc người dùng đã rời nhóm'
        );
      }
      expense.paidByMemberId = dto.paidByMemberId;
    }

    if (dto.spentAt !== undefined) {
      expense.spentAt = new Date(dto.spentAt);
    }

    if (dto.category !== undefined) {
      expense.categoryId = dto.category ?? null;
    }

    if (dto.receiptUrl !== undefined) {
      expense.receiptUrl = dto.receiptUrl;
    }

    let currentSharesChanged = false;
    let shareEntities = expense.shares ?? [];

    if (dto.amount !== undefined || dto.split !== undefined) {
      const newAmount = dto.amount !== undefined ? dto.amount : expense.amount;
      const newPayer = dto.paidByMemberId !== undefined ? dto.paidByMemberId : expense.paidByMemberId;

      const amountBig = parseMoney(newAmount);
      if (amountBig === 0n) {
        throw new BusinessException(ExpenseErrorCode.INVALID_AMOUNT, 'Số tiền khoản chi phải lớn hơn 0');
      }

      const splitDto = dto.split ?? this.buildSplitDtoFromCurrent(expense, shareEntities);

      const splitInput = this.dtoToSplitInput(splitDto, newPayer);
      this.validateSplitMembers(splitInput, memberIds);

      const computedShares = computeShares(newAmount, newPayer, splitInput);

      expense.amount = newAmount;
      expense.splitType = this.splitKindToSplitType(splitDto.kind);

      if (shareEntities.length > 0) {
        await this.shareRepo.delete({ expenseId: expense.id });
      }

      shareEntities = Object.entries(computedShares).map(([gmId, amt]) =>
        this.shareRepo.create({
          expenseId: expense.id,
          groupMemberId: gmId,
          amount: amt
        })
      );
      shareEntities = await this.shareRepo.save(shareEntities);
      currentSharesChanged = true;
    }

    expense.version = expense.version + 1;
    expense.updatedAt = new Date();
    const savedExpense = await this.expenseRepo.save(expense);
    if (!currentSharesChanged) {
      shareEntities = expense.shares ?? [];
    }

    const afterData = this.expenseToLedgerData(savedExpense, shareEntities);
    await this.ledgerRepo.save(
      this.ledgerRepo.create({
        groupId,
        actorUserId,
        action: 'EXPENSE_UPDATED',
        targetType: 'EXPENSE',
        targetId: savedExpense.id,
        beforeData,
        afterData
      })
    );

    this.dispatchNotificationAsync({
      type: 'EXPENSE_UPDATED',
      groupId,
      expenseId: savedExpense.id,
      createdByUserId: actorUserId,
      amount: savedExpense.amount
    });

    return this.toResponse(savedExpense, shareEntities, []);
  }

  @Transactional()
  async deleteExpense(expenseId: string, actorUserId: string): Promise<void> {
    const expense = await this.expenseRepo.findOne({
      where: { id: expenseId },
      relations: ['shares']
    });
    if (!expense) {
      throw new NotFoundException('Không tìm thấy khoản chi');
    }

    if (expense.status === 'LOCKED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_LOCKED,
        'Khoản chi đã bị khóa — không thể xóa trực tiếp. Hãy tạo khoản chi điều chỉnh bù lại thay thế.',
        HttpStatus.BAD_REQUEST
      );
    }
    if (expense.status === 'DELETED') {
      return;
    }

    if (expense.createdBy !== actorUserId) {
      throw new BusinessException(
        ExpenseErrorCode.NOT_CREATOR,
        'Chỉ người nhập liệu mới xóa được khoản chi này',
        HttpStatus.FORBIDDEN
      );
    }

    await this.groupsService.assertGroupWritable(expense.groupId);

    const beforeData = this.expenseToLedgerData(expense, expense.shares ?? []);
    expense.status = 'DELETED';
    expense.version = expense.version + 1;
    expense.updatedAt = new Date();
    const saved = await this.expenseRepo.save(expense);

    const afterData = this.expenseToLedgerData(saved, expense.shares ?? []);
    await this.ledgerRepo.save(
      this.ledgerRepo.create({
        groupId: expense.groupId,
        actorUserId,
        action: 'EXPENSE_DELETED',
        targetType: 'EXPENSE',
        targetId: saved.id,
        beforeData,
        afterData
      })
    );
  }

  @Transactional()
  async createAdjustment(
    expenseId: string,
    actorUserId: string,
    dto: CreateAdjustmentDto
  ): Promise<ExpenseResponseDto> {
    const originalExpense = await this.expenseRepo.findOne({
      where: { id: expenseId },
      relations: ['shares']
    });
    if (!originalExpense) {
      throw new NotFoundException('Không tìm thấy khoản chi gốc');
    }

    if (originalExpense.status === 'DELETED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_DELETED,
        'Khoản chi gốc đã bị xóa, không thể điều chỉnh',
        HttpStatus.BAD_REQUEST
      );
    }

    if (originalExpense.createdBy !== actorUserId) {
      throw new BusinessException(
        ExpenseErrorCode.NOT_CREATOR,
        'Chỉ người nhập liệu gốc mới tạo được khoản chi điều chỉnh cho khoản chi này',
        HttpStatus.FORBIDDEN
      );
    }

    await this.groupsService.assertGroupWritable(originalExpense.groupId);

    const deltaBig = parseMoney(dto.delta, { allowNegative: true });
    if (deltaBig === 0n) {
      throw new BusinessException(
        ExpenseErrorCode.ADJUSTMENT_DELTA_ZERO,
        'delta phải khác 0 (dương để tăng, âm để giảm khoản chi gốc)'
      );
    }

    const originalAmount = parseMoney(originalExpense.amount);
    const newTotal = originalAmount + deltaBig;
    if (newTotal < 0n) {
      throw new BusinessException(ExpenseErrorCode.INVALID_AMOUNT, 'Tổng số tiền sau điều chỉnh không được âm');
    }
    const newTotalStr = formatMoney(newTotal);

    const groupId = originalExpense.groupId;
    const payerId = originalExpense.paidByMemberId;

    const sharesOriginalMap = new Map<string, MoneyString>();
    for (const sh of originalExpense.shares ?? []) {
      sharesOriginalMap.set(sh.groupMemberId, sh.amount);
    }

    const originalShareSum = Array.from(sharesOriginalMap.values()).reduce((s, v) => s + parseMoney(v), 0n);

    let computedShares: Record<string, MoneyString>;
    if (deltaBig > 0n) {
      const deltaTotal = deltaBig;
      const extra: Record<string, MoneyString> = {};
      for (const [mId, amtStr] of sharesOriginalMap.entries()) {
        if (sharesOriginalMap.size === 1) {
          extra[mId] = formatMoney(deltaTotal);
          break;
        }
        const base = (parseMoney(amtStr) * deltaTotal) / originalShareSum;
        extra[mId] = formatMoney(base);
      }
      let allocated = 0n;
      for (const v of Object.values(extra)) allocated += parseMoney(v);
      const remain = deltaTotal - allocated;
      if (remain !== 0n) {
        if (!(payerId in extra)) {
          extra[payerId] = '0';
        }
        extra[payerId] = formatMoney(parseMoney(extra[payerId]) + remain);
      }

      computedShares = {};
      for (const [mId, amtStr] of sharesOriginalMap.entries()) {
        computedShares[mId] = formatMoney(parseMoney(amtStr) + parseMoney(extra[mId] ?? '0'));
      }
    } else {
      const decreaseTotal = -deltaBig;
      const decrease: Record<string, bigint> = {};
      let allocatedDecrease = 0n;
      for (const [mId, amtStr] of sharesOriginalMap.entries()) {
        if (sharesOriginalMap.size === 1) {
          decrease[mId] = decreaseTotal;
          allocatedDecrease = decreaseTotal;
          break;
        }
        const d = (parseMoney(amtStr) * decreaseTotal) / originalShareSum;
        decrease[mId] = d;
        allocatedDecrease += d;
      }
      const remainD = decreaseTotal - allocatedDecrease;
      if (remainD !== 0n) {
        if (!(payerId in decrease)) {
          decrease[payerId] = 0n;
        }
        decrease[payerId] += remainD;
      }

      computedShares = {};
      for (const [mId, amtStr] of sharesOriginalMap.entries()) {
        const afterSub = parseMoney(amtStr) - (decrease[mId] ?? 0n);
        if (afterSub < 0n) {
          computedShares[mId] = '0';
        } else {
          computedShares[mId] = formatMoney(afterSub);
        }
      }
    }

    let totalShares = 0n;
    for (const v of Object.values(computedShares)) totalShares += parseMoney(v);
    if (totalShares !== newTotal) {
      const diff = newTotal - totalShares;
      if (!(payerId in computedShares)) {
        computedShares[payerId] = '0';
      }
      computedShares[payerId] = formatMoney(parseMoney(computedShares[payerId]) + diff);
    }

    const now = new Date();
    const adjExpense = this.expenseRepo.create({
      groupId,
      title: `Điều chỉnh: ${originalExpense.title}`,
      description: `Điều chỉnh: ${originalExpense.title} — ${dto.reason}`,
      categoryId: originalExpense.categoryId,
      paidByMemberId: payerId,
      createdBy: actorUserId,
      amount: newTotalStr,
      splitType: originalExpense.splitType,
      receiptUrl: null,
      status: originalExpense.status === 'LOCKED' ? 'LOCKED' : 'ACTIVE',
      version: 1,
      adjustsExpenseId: originalExpense.id,
      adjustmentReason: dto.reason,
      spentAt: now
    });
    const savedAdj = await this.expenseRepo.save(adjExpense);

    const shareEntities = Object.entries(computedShares).map(([gmId, amt]) =>
      this.shareRepo.create({
        expenseId: savedAdj.id,
        groupMemberId: gmId,
        amount: amt
      })
    );
    await this.shareRepo.save(shareEntities);

    await this.ledgerRepo.save(
      this.ledgerRepo.create({
        groupId,
        actorUserId,
        action: 'EXPENSE_ADJUSTED',
        targetType: 'EXPENSE',
        targetId: savedAdj.id,
        beforeData: { originalExpenseId: originalExpense.id, delta: dto.delta, reason: dto.reason },
        afterData: this.expenseToLedgerData(savedAdj, shareEntities)
      })
    );

    this.dispatchNotificationAsync({
      type: 'EXPENSE_ADJUSTED',
      groupId,
      expenseId: savedAdj.id,
      paidByMemberId: payerId,
      createdByUserId: actorUserId,
      amount: savedAdj.amount
    });

    return this.toResponse(savedAdj, shareEntities, []);
  }

  async getActiveExpensesForBalance(groupId: string): Promise<ExpenseForBalance[]> {
    const expenses = await this.expenseRepo.find({
      where: { groupId, status: 'ACTIVE' },
      relations: ['shares']
    });

    return expenses.map((e) => ({
      id: e.id,
      groupId: e.groupId,
      paidByMemberId: e.paidByMemberId,
      amount: e.amount,
      status: e.status,
      shares: (e.shares ?? []).map((s) => ({
        groupMemberId: s.groupMemberId,
        amount: s.amount
      }))
    }));
  }

  async lockAllActiveExpenses(groupId: string, manager: EntityManager = this.dataSource.manager): Promise<number> {
    const repo = manager.getRepository(ExpenseEntity);
    const result = await repo
      .createQueryBuilder()
      .update(ExpenseEntity)
      .set({ status: 'LOCKED', updatedAt: new Date() })
      .where('group_id = :groupId AND status = :status', { groupId, status: 'ACTIVE' })
      .returning('id')
      .execute();

    const updatedCount = Array.isArray(result.raw) ? result.raw.length : (result.affected ?? 0);
    const ids: string[] = Array.isArray(result.raw) ? result.raw.map((r: { id: string }) => r.id) : [];

    if (ids.length > 0) {
      const ledgerRepo = manager.getRepository(LedgerEntryEntity);
      const action = 'EXPENSE_LOCKED' as const;
      const targetType = 'EXPENSE' as const;
      const entries = ids.map((id) => ({
        groupId,
        actorUserId: '00000000-0000-4000-8000-000000000000',
        action,
        targetType,
        targetId: id,
        beforeData: { statusBefore: 'ACTIVE' },
        afterData: { statusAfter: 'LOCKED' },
        createdAt: new Date()
      }));
      await ledgerRepo.save(ledgerRepo.create(entries));
    }

    return updatedCount;
  }

  private buildSplitDtoFromCurrent(expense: ExpenseEntity, shares: ExpenseShareEntity[]): CreateExpenseSplitDto {
    switch (expense.splitType) {
      case 'EQUAL':
        return {
          kind: SplitTypeDto.EQUAL,
          participants: shares.map((s) => s.groupMemberId)
        };
      case 'EXACT': {
        const amounts: Record<string, string> = {};
        for (const s of shares) amounts[s.groupMemberId] = s.amount;
        return { kind: SplitTypeDto.EXACT, amounts };
      }
      case 'PERCENTAGE': {
        const total = parseMoney(expense.amount);
        const percents: Record<string, number> = {};
        for (const s of shares) {
          const share = parseMoney(s.amount);
          const pct = total === 0n ? 0 : Math.round(Number((share * 1000000n) / total)) / 10000;
          percents[s.groupMemberId] = pct;
        }
        return { kind: SplitTypeDto.PERCENTAGE, percents };
      }
      case 'SHARE': {
        const minimalShares: Record<string, number> = {};
        for (const s of shares) {
          const n = Number(s.amount);
          minimalShares[s.groupMemberId] = Math.max(1, Math.round(n));
        }
        return { kind: SplitTypeDto.SHARE, shares: minimalShares };
      }
    }
  }

  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  private dtoToSplitInput(dto: CreateExpenseSplitDto, payerId: string): SplitInput {
    switch (dto.kind) {
      case SplitTypeDto.EQUAL: {
        if (!dto.participants || dto.participants.length === 0) {
          throw new BusinessException(ExpenseErrorCode.INVALID_SPLIT, 'Kiểu chia EQUAL cần danh sách participants');
        }
        return { kind: 'EQUAL', participants: dto.participants };
      }
      case SplitTypeDto.EXACT: {
        if (!dto.amounts || Object.keys(dto.amounts).length === 0) {
          throw new BusinessException(
            ExpenseErrorCode.INVALID_SPLIT,
            'Kiểu chia EXACT cần map amounts (group_member_id -> moneyString)'
          );
        }
        return { kind: 'EXACT', amounts: dto.amounts };
      }
      case SplitTypeDto.PERCENTAGE: {
        if (!dto.percents || Object.keys(dto.percents).length === 0) {
          throw new BusinessException(
            ExpenseErrorCode.INVALID_SPLIT,
            'Kiểu chia PERCENTAGE cần map percents (group_member_id -> %)'
          );
        }
        return { kind: 'PERCENTAGE', percents: dto.percents };
      }
      case SplitTypeDto.SHARE: {
        if (!dto.shares || Object.keys(dto.shares).length === 0) {
          throw new BusinessException(
            ExpenseErrorCode.INVALID_SPLIT,
            'Kiểu chia SHARE cần map shares (group_member_id -> số suất)'
          );
        }
        return { kind: 'SHARES', shares: dto.shares };
      }
    }
  }

  private validateSplitMembers(input: SplitInput, validMemberIds: Set<string>): void {
    let ids: string[] = [];
    switch (input.kind) {
      case 'EQUAL':
        ids = input.participants;
        break;
      case 'EXACT':
        ids = Object.keys(input.amounts);
        break;
      case 'PERCENTAGE':
        ids = Object.keys(input.percents);
        break;
      case 'SHARES':
        ids = Object.keys(input.shares);
        break;
    }
    for (const id of ids) {
      if (!validMemberIds.has(id)) {
        throw new BusinessException(
          ExpenseErrorCode.INVALID_SPLIT,
          `group_member_id ${id} không thuộc nhóm này hoặc đã rời nhóm`
        );
      }
    }
  }

  private splitKindToSplitType(kind: SplitTypeDto): 'EQUAL' | 'EXACT' | 'PERCENTAGE' | 'SHARE' {
    switch (kind) {
      case SplitTypeDto.EQUAL:
        return 'EQUAL';
      case SplitTypeDto.EXACT:
        return 'EXACT';
      case SplitTypeDto.PERCENTAGE:
        return 'PERCENTAGE';
      case SplitTypeDto.SHARE:
        return 'SHARE';
    }
  }

  private expenseToLedgerData(e: ExpenseEntity, shares: ExpenseShareEntity[]): Record<string, unknown> {
    return {
      id: e.id,
      groupId: e.groupId,
      title: e.title,
      categoryId: e.categoryId,
      paidByMemberId: e.paidByMemberId,
      createdBy: e.createdBy,
      amount: e.amount,
      splitType: e.splitType,
      status: e.status,
      version: e.version,
      adjustsExpenseId: e.adjustsExpenseId,
      adjustmentReason: e.adjustmentReason,
      spentAt: e.spentAt.toISOString(),
      shares: shares.map((s) => ({ groupMemberId: s.groupMemberId, amount: s.amount }))
    };
  }

  private toResponse(e: ExpenseEntity, shares: ExpenseShareEntity[], adjustments: unknown[]): ExpenseResponseDto {
    const resp: ExpenseResponseDto = {
      id: e.id,
      groupId: e.groupId,
      description: e.description ?? e.title,
      amount: e.amount,
      paidByMemberId: e.paidByMemberId,
      createdByUserId: e.createdBy,
      spentAt: e.spentAt,
      categoryId: e.categoryId,
      receiptUrl: e.receiptUrl,
      status: e.status,
      splitType: e.splitType as SplitTypeDto,
      version: e.version,
      shares: shares.map((s) => ({
        groupMemberId: s.groupMemberId,
        amount: s.amount
      })),
      adjustment: {
        adjustsExpenseId: e.adjustsExpenseId,
        reason: e.adjustmentReason
      },
      createdAt: e.createdAt,
      updatedAt: e.updatedAt
    };
    if (adjustments.length > 0) {
      resp.adjustments = adjustments;
    }
    return resp;
  }

  private dispatchNotificationAsync(payload: Record<string, unknown>): void {
    setTimeout(() => {
      try {
        this.logger.log(
          `NOTIFICATION_DISPATCHED (placeholder): ${JSON.stringify({
            type: payload.type,
            groupId: payload.groupId
          })}`
        );
      } catch (err) {
        this.logger.warn('Notification dispatch (placeholder) failed silently: ' + err);
      }
    }, 0);
  }
}
