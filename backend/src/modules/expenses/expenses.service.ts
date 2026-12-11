import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, In, Not, QueryFailedError, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import {
  computeShares,
  formatMoney,
  isValidMoneyString,
  MoneyString,
  parseMoney,
  SplitInput,
  SplitValidationError
} from 'src/common/money';
import { decodeSpentAtCursor, encodeSpentAtCursor } from 'src/common/pagination/spent-at-cursor';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerTargetType } from 'src/modules/ledger/constants/ledger-target-type.constant';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { ApprovalDecision, deriveStatus, initialDecisions, requiredApprovers } from './approval-rules';
import { ExpenseErrorCode } from './constants/expense-error-code.constant';
import {
  CreateExpenseDto,
  CreateExpenseSplitDto,
  ExpenseResponseDto,
  SplitTypeDto,
  UpdateExpenseDto
} from './dto/expense.dto';
import { OfflineDiscardDto } from './dto/offline-discard.dto';
import { ExpenseApprovalEntity } from './entities/expense-approval.entity';
import { ExpenseCategoryEntity } from './entities/expense-category.entity';
import { ExpenseEntity, SplitType } from './entities/expense.entity';
import { ExpenseShareEntity } from './entities/expense-share.entity';
import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';

/** `idempotency_keys.target_type` của các thao tác trên một khoản chi đã có (G3-8). */
type ExpenseChangeKeyType = 'EXPENSE_UPDATE' | 'EXPENSE_DELETE' | 'EXPENSE_OFFLINE_DISCARD';

@Injectable()
export class ExpensesService {
  constructor(
    @InjectRepository(ExpenseEntity) private readonly expenseRepo: Repository<ExpenseEntity>,
    @InjectRepository(ExpenseShareEntity) private readonly shareRepo: Repository<ExpenseShareEntity>,
    @InjectRepository(ExpenseApprovalEntity) private readonly approvalRepo: Repository<ExpenseApprovalEntity>,
    @InjectRepository(ExpenseCategoryEntity) private readonly categoryRepo: Repository<ExpenseCategoryEntity>,
    @InjectRepository(IdempotencyKeyEntity) private readonly idempotencyRepo: Repository<IdempotencyKeyEntity>,
    private readonly groupsService: GroupsService,
    private readonly ledgerService: LedgerService,
    private readonly notificationsService: NotificationsService
  ) {}

  /**
   * Tạo khoản chi, chống ghi trùng theo `Idempotency-Key` (QT-23): gửi lại cùng khóa
   * thì trả khoản chi đã tạo lần trước. Chạy NGOÀI transaction để bắt được lỗi 23505
   * của request chạy đua — transaction đã hỏng thì không truy vấn tiếp được.
   */
  async createExpenseOnce(
    groupId: string,
    actorUserId: string,
    dto: CreateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    if (idempotencyKey === undefined) return this.createExpense(groupId, actorUserId, dto);
    this.assertIdempotencyKeyFormat(idempotencyKey);
    try {
      return await this.createExpense(groupId, actorUserId, dto, idempotencyKey);
    } catch (error) {
      if (!this.isIdempotencyKeyConflict(error)) throw error;
      const replay = await this.findIdempotentResult(idempotencyKey, actorUserId, groupId);
      if (!replay) throw error;
      return replay;
    }
  }

  @Transactional()
  async createExpense(
    groupId: string,
    actorUserId: string,
    dto: CreateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    // Gửi lại một thao tác đã ghi: trả bản cũ trước mọi kiểm tra — nhóm có bị lưu trữ sau đó
    // thì khoản chi vẫn đã tồn tại; không ghi nhật ký, không gửi thông báo lần hai.
    if (idempotencyKey) {
      const replay = await this.findIdempotentResult(idempotencyKey, actorUserId, groupId);
      if (replay) return replay;
    }
    await this.groupsService.assertGroupWritable(groupId);
    await this.assertCategoryInGroup(groupId, dto.category);

    const memberIds = await this.activeMemberIds(groupId);
    this.assertPayerIsMember(dto.paidByMemberId, memberIds);
    const shares = this.computeSharesOrThrow(dto.amount, dto.paidByMemberId, this.toSplitInput(dto.split), memberIds);
    const decisions = await this.planApprovals(groupId, shares, dto.paidByMemberId, actorUserId);

    const expense = await this.expenseRepo.save(
      this.expenseRepo.create({
        groupId,
        title: dto.title,
        description: dto.description ?? null,
        categoryId: dto.category ?? null,
        paidByMemberId: dto.paidByMemberId,
        createdBy: actorUserId,
        amount: dto.amount,
        splitType: this.toSplitType(dto.split.kind),
        receiptUrl: dto.receiptUrl ?? null,
        status: deriveStatus(Object.values(decisions)),
        version: 1,
        spentAt: new Date(dto.spentAt)
      })
    );
    const shareEntities = await this.saveShares(expense.id, shares);
    const approvals = await this.replaceApprovals(expense.id, decisions);

    // Ghi khóa TRƯỚC nhật ký/thông báo: request chạy đua vi phạm UNIQUE ở đây và rollback
    // cả khoản chi lẫn phần chia của nó, không kịp đăng ký nhật ký.
    if (idempotencyKey) {
      await this.idempotencyRepo.insert({
        key: idempotencyKey,
        userId: actorUserId,
        groupId,
        targetType: 'EXPENSE',
        targetId: expense.id
      });
    }

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId,
      action: LedgerEntryType.EXPENSE_CREATED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: expense.id,
      afterData: this.toLedgerData(expense, shareEntities)
    });

    // Đặt SAU khối kiểm Idempotency-Key replay ở đầu hàm: gửi lại cùng khoá trả về sớm, không bao giờ chạm tới đây.
    this.notifyExpenseCreated(actorUserId, expense, Object.keys(shares));

    return this.toResponse(expense, shareEntities, approvals);
  }

  async listExpenses(
    groupId: string,
    limit: number = 20,
    cursorRaw: string | undefined
  ): Promise<{ items: ExpenseResponseDto[]; nextCursor: string | null; total: number }> {
    // limit đã được CursorPaginationQueryDto kiểm tra (số nguyên 1-100) ở tầng controller.

    const total = await this.expenseRepo.count({
      where: { groupId, status: Not('DELETED') }
    });

    // Tên thuộc tính (spentAt), không phải tên cột (spent_at): take() kèm join khiến
    // TypeORM tự dựng truy vấn con theo orderBy, và nó chỉ hiểu tên thuộc tính.
    const qb = this.expenseRepo
      .createQueryBuilder('e')
      .leftJoinAndSelect('e.shares', 'shares')
      .where('e.groupId = :groupId', { groupId })
      .andWhere('e.status != :deleted', { deleted: 'DELETED' })
      .orderBy('e.spentAt', 'DESC')
      .addOrderBy('e.id', 'DESC')
      .take(limit + 1);

    if (cursorRaw) {
      const cursor = decodeSpentAtCursor(cursorRaw);
      qb.andWhere(
        new Brackets((q) => {
          q.where('e.spentAt < :spentAt', { spentAt: cursor.spentAt }).orWhere(
            new Brackets((qq) => {
              qq.where('e.spentAt = :spentAt', { spentAt: cursor.spentAt }).andWhere('e.id < :id', { id: cursor.id });
            })
          );
        })
      );
    }

    const rows = await qb.getMany();
    const hasMore = rows.length > limit;
    const items = hasMore ? rows.slice(0, limit) : rows;

    let nextCursor: string | null = null;
    if (hasMore) {
      const last = items[items.length - 1];
      nextCursor = encodeSpentAtCursor(last.spentAt, last.id);
    }

    const approvals = await this.approvalsOf(items.map((e) => e.id));
    return {
      items: items.map((e) =>
        this.toResponse(
          e,
          e.shares ?? [],
          approvals.filter((a) => a.expenseId === e.id)
        )
      ),
      nextCursor,
      total
    };
  }

  /// Tổng chi tiêu của nhóm (ACTIVE + LOCKED) — dùng cho thẻ tổng quan nhóm. Khoản chờ đồng thuận chưa tính (ĐT-03).
  // ponytail: cộng dồn ở app (bigint) thay vì SUM() trong SQL, tránh lệ thuộc kiểu numeric của driver.
  async getTotalSpent(groupId: string): Promise<MoneyString> {
    const rows = await this.expenseRepo.find({
      where: { groupId, status: In(['ACTIVE', 'LOCKED']) },
      select: ['amount']
    });
    const total = rows.reduce((sum, r) => sum + parseMoney(r.amount), 0n);
    return formatMoney(total);
  }

  async getExpenseDetail(expenseId: string, userId: string): Promise<ExpenseResponseDto> {
    const expense = await this.expenseRepo.findOne({ where: { id: expenseId }, relations: ['shares'] });
    if (!expense || !(await this.groupsService.getMembership(expense.groupId, userId))) {
      throw this.notFound();
    }
    return this.toResponse(expense, expense.shares ?? [], await this.approvalsOf([expense.id]));
  }

  /**
   * Sửa khoản chi có `Idempotency-Key` (G3-8): gửi lại cùng khóa trả trạng thái hiện tại, không ghi thêm —
   * kể cả khi `version` gửi lên đã cũ vì chính lần trước đã tăng nó (ca mất phản hồi).
   */
  async updateExpenseOnce(
    expenseId: string,
    actorUserId: string,
    dto: UpdateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    if (idempotencyKey === undefined) return this.updateExpense(expenseId, actorUserId, dto);
    this.assertIdempotencyKeyFormat(idempotencyKey);
    try {
      return await this.updateExpense(expenseId, actorUserId, dto, idempotencyKey);
    } catch (error) {
      if (!this.isIdempotencyKeyConflict(error)) throw error;
      if (!(await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_UPDATE'))) throw error;
      return this.getExpenseDetail(expenseId, actorUserId);
    }
  }

  async deleteExpenseOnce(expenseId: string, actorUserId: string, idempotencyKey?: string): Promise<void> {
    if (idempotencyKey === undefined) return this.deleteExpense(expenseId, actorUserId);
    this.assertIdempotencyKeyFormat(idempotencyKey);
    try {
      await this.deleteExpense(expenseId, actorUserId, idempotencyKey);
    } catch (error) {
      if (!this.isIdempotencyKeyConflict(error)) throw error;
      if (!(await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_DELETE'))) throw error;
    }
  }

  /** Ghi nhật ký một thay đổi ngoại tuyến bị loại; gửi lại cùng khóa không ghi lần hai (G3-8, Mục 3.3). */
  async recordOfflineDiscardOnce(
    expenseId: string,
    actorUserId: string,
    dto: OfflineDiscardDto,
    idempotencyKey?: string
  ): Promise<void> {
    if (idempotencyKey === undefined) {
      throw new BusinessException(ExpenseErrorCode.INVALID_IDEMPOTENCY_KEY, 'Thiếu Idempotency-Key');
    }
    this.assertIdempotencyKeyFormat(idempotencyKey);
    try {
      await this.recordOfflineDiscard(expenseId, actorUserId, dto, idempotencyKey);
    } catch (error) {
      if (!this.isIdempotencyKeyConflict(error)) throw error;
      if (!(await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_OFFLINE_DISCARD'))) {
        throw error;
      }
    }
  }

  /** Nhật ký chính là thao tác ở đây nên ghi cùng transaction với dòng khóa, không ghi sau commit. */
  @Transactional()
  async recordOfflineDiscard(
    expenseId: string,
    actorUserId: string,
    dto: OfflineDiscardDto,
    idempotencyKey: string
  ): Promise<void> {
    if (await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_OFFLINE_DISCARD')) return;
    const expense = await this.expenseRepo.findOne({ where: { id: expenseId } });
    if (!expense || !(await this.groupsService.getMembership(expense.groupId, actorUserId))) {
      throw this.notFound();
    }
    this.assertCreator(expense, actorUserId, 'Chỉ người tạo khoản chi mới ghi được thay đổi ngoại tuyến của nó');
    await this.saveIdempotencyKey(idempotencyKey, actorUserId, expense, 'EXPENSE_OFFLINE_DISCARD');
    await this.ledgerService.append({
      groupId: expense.groupId,
      actorUserId,
      action: LedgerEntryType.EXPENSE_OFFLINE_CHANGE_DISCARDED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: expense.id,
      beforeData: null,
      afterData: { op: dto.op, reason: dto.reason, clientTimestamp: dto.clientTimestamp, changes: dto.changes ?? {} }
    });
  }

  @Transactional()
  async updateExpense(
    expenseId: string,
    actorUserId: string,
    dto: UpdateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    const expense = await this.lockExpenseForWrite(expenseId, actorUserId);
    // Kiểm SAU khi khóa dòng: request cùng khóa chạy đua chờ ở khóa dòng, tới lượt thì đã thấy khóa của request trước.
    if (idempotencyKey && (await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_UPDATE'))) {
      return this.getExpenseDetail(expenseId, actorUserId);
    }

    if (expense.status === 'DELETED') {
      throw new BusinessException(ExpenseErrorCode.EXPENSE_DELETED, 'Khoản chi đã bị xóa — không thể sửa');
    }
    this.assertCreator(expense, actorUserId, 'Chỉ người tạo mới sửa được khoản chi này');
    if (expense.version !== dto.version) {
      throw new BusinessException(
        ExpenseErrorCode.VERSION_CONFLICT,
        'Khoản chi này đã thay đổi kể từ lúc bạn mở nó, hãy xem lại',
        HttpStatus.CONFLICT
      );
    }

    // QT-05/QT-16: LOCKED chỉ cho sửa mô tả, danh mục, ảnh hóa đơn.
    const touchesBalance = dto.amount !== undefined || dto.split !== undefined || dto.paidByMemberId !== undefined;
    if (expense.status === 'LOCKED' && (touchesBalance || dto.spentAt !== undefined)) {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_LOCKED,
        'Khoản chi đã bị khóa — chỉ sửa được mô tả, danh mục và ảnh hóa đơn. Hãy tạo khoản chi mới để bù phần chênh lệch.'
      );
    }

    await this.groupsService.assertGroupWritable(expense.groupId);

    let shareEntities = await this.shareRepo.find({ where: { expenseId: expense.id } });
    const beforeData = this.toLedgerData(expense, shareEntities);

    if (dto.title !== undefined) {
      expense.title = dto.title;
    }
    if (dto.description !== undefined) {
      expense.description = dto.description;
    }
    if (dto.category !== undefined) {
      await this.assertCategoryInGroup(expense.groupId, dto.category);
      expense.categoryId = dto.category ?? null;
    }
    if (dto.receiptUrl !== undefined) {
      expense.receiptUrl = dto.receiptUrl;
    }
    if (dto.spentAt !== undefined) {
      expense.spentAt = new Date(dto.spentAt);
    }

    let decisions: Record<string, ApprovalDecision> | null = null;
    if (touchesBalance) {
      const memberIds = await this.activeMemberIds(expense.groupId);
      this.assertNoLeftMember(expense, shareEntities, memberIds);
      const payer = dto.paidByMemberId ?? expense.paidByMemberId;
      this.assertPayerIsMember(payer, memberIds);

      const amount = dto.amount ?? expense.amount;
      const splitInput = dto.split ? this.toSplitInput(dto.split) : this.currentSplitInput(expense, shareEntities);
      const shares = this.computeSharesOrThrow(amount, payer, splitInput, memberIds);

      expense.amount = amount;
      expense.paidByMemberId = payer;
      if (dto.split) {
        expense.splitType = this.toSplitType(dto.split.kind);
      }

      await this.shareRepo.delete({ expenseId: expense.id });
      shareEntities = await this.saveShares(expense.id, shares);

      // ĐT-07: đổi tiền/chia/người trả → mọi người đồng thuận lại từ đầu, khoản chi ra khỏi số dư tới khi đủ.
      decisions = await this.planApprovals(expense.groupId, shares, payer, actorUserId);
      expense.status = deriveStatus(Object.values(decisions));
    }

    expense.version += 1;
    const saved = await this.expenseRepo.save(expense);
    const approvals = decisions ? await this.replaceApprovals(saved.id, decisions) : await this.approvalsOf([saved.id]);
    if (idempotencyKey) await this.saveIdempotencyKey(idempotencyKey, actorUserId, saved, 'EXPENSE_UPDATE');

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: LedgerEntryType.EXPENSE_UPDATED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: saved.id,
      beforeData,
      afterData: this.toLedgerData(saved, shareEntities)
    });

    this.notifyExpenseUpdated(actorUserId, saved, shareEntities, touchesBalance);

    return this.toResponse(saved, shareEntities, approvals);
  }

  @Transactional()
  async deleteExpense(expenseId: string, actorUserId: string, idempotencyKey?: string): Promise<void> {
    const expense = await this.lockExpenseForWrite(expenseId, actorUserId);
    if (idempotencyKey && (await this.findIdempotentChange(idempotencyKey, actorUserId, expenseId, 'EXPENSE_DELETE'))) {
      return;
    }

    if (expense.status === 'DELETED') {
      return;
    }
    if (expense.status === 'LOCKED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_LOCKED,
        'Khoản chi đã bị khóa — không thể xóa. Hãy tạo khoản chi mới để bù phần chênh lệch.'
      );
    }
    this.assertCreator(expense, actorUserId, 'Chỉ người tạo mới xóa được khoản chi này');
    await this.groupsService.assertGroupWritable(expense.groupId);

    const shares = await this.shareRepo.find({ where: { expenseId: expense.id } });
    this.assertNoLeftMember(expense, shares, await this.activeMemberIds(expense.groupId));
    const beforeData = this.toLedgerData(expense, shares);

    expense.status = 'DELETED';
    expense.version += 1;
    const saved = await this.expenseRepo.save(expense);
    if (idempotencyKey) await this.saveIdempotencyKey(idempotencyKey, actorUserId, saved, 'EXPENSE_DELETE');

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: LedgerEntryType.EXPENSE_DELETED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: saved.id,
      beforeData,
      afterData: this.toLedgerData(saved, shares)
    });
  }

  /**
   * ĐT-04/ĐT-05/ĐT-06: một người cần đồng thuận trả lời. Khoá dòng khoản chi để hai người trả lời cùng lúc
   * không cùng đọc trạng thái cũ. Luôn UPDATE dòng `expenses` (kể cả khi trạng thái không đổi) để trigger tăng
   * `revision` — mobile thấy câu trả lời mới qua `/changes`. KHÔNG tăng `version`: bản sửa đang xếp hàng của
   * người tạo không bị VERSION_CONFLICT oan.
   */
  @Transactional()
  async decideExpense(
    expenseId: string,
    actorUserId: string,
    decision: 'APPROVED' | 'REJECTED',
    reason: string | null
  ): Promise<ExpenseResponseDto> {
    const expense = await this.lockExpenseForWrite(expenseId, actorUserId);
    if (expense.status !== 'PENDING_APPROVAL' && expense.status !== 'REJECTED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_NOT_PENDING,
        'Khoản chi không còn chờ đồng thuận',
        HttpStatus.CONFLICT
      );
    }
    await this.groupsService.assertGroupWritable(expense.groupId);

    const member = await this.groupsService.getMembership(expense.groupId, actorUserId);
    const approvals = await this.approvalsOf([expense.id]);
    const mine = approvals.find((a) => a.groupMemberId === member?.id);
    if (!mine) {
      throw new BusinessException(
        ExpenseErrorCode.NOT_APPROVER,
        'Bạn không nằm trong danh sách cần đồng thuận khoản chi này',
        HttpStatus.FORBIDDEN
      );
    }

    mine.decision = decision;
    mine.reason = decision === 'REJECTED' ? reason : null;
    mine.decidedAt = new Date();
    await this.approvalRepo.save(mine);

    const before = expense.status;
    const status = deriveStatus(approvals.map((a) => a.decision));
    await this.expenseRepo
      .createQueryBuilder()
      .update(ExpenseEntity)
      .set({ status }) // TypeORM tự thêm updated_at; trigger BEFORE UPDATE tăng revision kể cả khi status không đổi
      .where('id = :id', { id: expense.id })
      .execute();
    const saved = await this.expenseRepo.findOneOrFail({ where: { id: expense.id }, relations: ['shares'] });

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: decision === 'APPROVED' ? LedgerEntryType.EXPENSE_APPROVED : LedgerEntryType.EXPENSE_REJECTED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: saved.id,
      beforeData: { status: before },
      afterData: { status, memberId: mine.groupMemberId, reason: mine.reason, title: saved.title, amount: saved.amount }
    });
    this.notifyDecision(actorUserId, saved, decision, mine.reason, before);

    return this.toResponse(saved, saved.shares ?? [], approvals);
  }

  /**
   * Mục 7.4: khi một thanh toán của nhóm chuyển sang hoàn tất, mọi khoản chi đang
   * ACTIVE chuyển sang LOCKED. Module settlements gọi hàm này bên trong transaction
   * xác nhận thanh toán. Không ghi nhật ký: một lần thanh toán là một sự kiện, và người gọi ghi
   * đúng một dòng SETTLEMENT_CONFIRMED kèm số khoản chi vừa bị khoá (trả về ở đây).
   */
  async lockAllActiveExpenses(groupId: string): Promise<number> {
    const result = await this.expenseRepo
      .createQueryBuilder()
      .update(ExpenseEntity)
      .set({ status: 'LOCKED', version: () => 'version + 1' })
      .where('group_id = :groupId AND status = :status', { groupId, status: 'ACTIVE' })
      .execute();
    return result.affected ?? 0;
  }

  /**
   * Khóa dòng (SELECT ... FOR UPDATE) để mọi kiểm tra version/trạng thái sau đó
   * không bị request song song hoặc lệnh khóa khoản chi chen ngang (QT-05, QT-19).
   * Không nạp kèm shares vì Postgres không cho FOR UPDATE trên phía nullable của LEFT JOIN.
   */
  private async lockExpenseForWrite(expenseId: string, userId: string): Promise<ExpenseEntity> {
    const expense = await this.expenseRepo.findOne({
      where: { id: expenseId },
      lock: { mode: 'pessimistic_write' }
    });
    if (!expense || !(await this.groupsService.getMembership(expense.groupId, userId))) {
      throw this.notFound();
    }
    return expense;
  }

  // Trả 404 cả khi khoản chi tồn tại nhưng người gọi không thuộc nhóm, để không lộ UUID hợp lệ.
  private notFound(): BusinessException {
    return new BusinessException(ExpenseErrorCode.EXPENSE_NOT_FOUND, 'Không tìm thấy khoản chi', HttpStatus.NOT_FOUND);
  }

  private assertCreator(expense: ExpenseEntity, actorUserId: string, message: string): void {
    if (expense.createdBy !== actorUserId) {
      throw new BusinessException(ExpenseErrorCode.NOT_CREATOR, message, HttpStatus.FORBIDDEN);
    }
  }

  private async activeMemberIds(groupId: string): Promise<Set<string>> {
    const members = await this.groupsService.getActiveMembers(groupId);
    return new Set(members.map((m) => m.id));
  }

  /**
   * Người rời nhóm phải có số dư 0 lúc rời và không còn cách nào cân lại sau đó. Xoá hoặc đổi số tiền/cách
   * chia của khoản chi có họ (người trả hoặc người chia) sẽ làm số dư của họ lệch khỏi 0 vĩnh viễn — nên chặn.
   */
  private assertNoLeftMember(expense: ExpenseEntity, shares: ExpenseShareEntity[], memberIds: Set<string>): void {
    if (!memberIds.has(expense.paidByMemberId) || shares.some((s) => !memberIds.has(s.groupMemberId))) {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_INVOLVES_LEFT_MEMBER,
        'Khoản chi có thành viên đã rời nhóm nên không thể xoá hoặc sửa số tiền/cách chia.'
      );
    }
  }

  private assertPayerIsMember(payerId: string, memberIds: Set<string>): void {
    if (!memberIds.has(payerId)) {
      throw new BusinessException(
        ExpenseErrorCode.INVALID_PAID_BY,
        'Người trả tiền không thuộc nhóm này hoặc đã rời nhóm'
      );
    }
  }

  private async assertCategoryInGroup(groupId: string, categoryId: string | null | undefined): Promise<void> {
    if (!categoryId) return;
    const exists = await this.categoryRepo.exists({ where: { id: categoryId, groupId } });
    if (!exists) {
      throw new BusinessException(ExpenseErrorCode.INVALID_CATEGORY, 'Danh mục không thuộc nhóm này');
    }
  }

  /**
   * Kiểm cách chia y như lúc tạo khoản chi, trừ việc thành viên còn trong nhóm (người gọi tự kiểm).
   * Lịch định kỳ gọi lúc lưu quy tắc để lỗi cách chia lộ ra ngay, không đợi đến kỳ chạy mới tự tạm dừng.
   */
  assertSplitValid(amount: MoneyString, payerId: string, split: CreateExpenseSplitDto): void {
    const input = this.toSplitInput(split);
    this.computeSharesOrThrow(amount, payerId, input, new Set(this.splitMemberIds(input)));
  }

  private computeSharesOrThrow(
    amount: MoneyString,
    payerId: string,
    input: SplitInput,
    memberIds: Set<string>
  ): Record<string, MoneyString> {
    if (parseMoney(amount) === 0n) {
      throw new BusinessException(ExpenseErrorCode.INVALID_AMOUNT, 'Số tiền khoản chi phải lớn hơn 0');
    }
    for (const id of this.splitMemberIds(input)) {
      if (!memberIds.has(id)) {
        throw new BusinessException(
          ExpenseErrorCode.INVALID_SPLIT,
          `Thành viên ${id} không thuộc nhóm này hoặc đã rời nhóm`
        );
      }
    }
    try {
      return computeShares(amount, payerId, input);
    } catch (err) {
      if (err instanceof SplitValidationError) {
        throw new BusinessException(ExpenseErrorCode.INVALID_SPLIT, err.message);
      }
      throw err;
    }
  }

  /** Kiểm tra kiểu dữ liệu từng giá trị trong split — DTO chỉ kiểm được "là object". */
  private toSplitInput(split: CreateExpenseSplitDto): SplitInput {
    const invalid = (message: string) => new BusinessException(ExpenseErrorCode.INVALID_SPLIT, message);

    switch (split.kind) {
      case SplitTypeDto.EQUAL: {
        const participants = split.participants ?? [];
        if (participants.length === 0) throw invalid('Kiểu chia EQUAL cần danh sách participants');
        if (new Set(participants).size !== participants.length) throw invalid('participants bị trùng thành viên');
        return { kind: 'EQUAL', participants };
      }
      case SplitTypeDto.EXACT: {
        const amounts = split.amounts ?? {};
        const values = Object.values(amounts);
        if (values.length === 0) throw invalid('Kiểu chia EXACT cần map amounts');
        if (!values.every((v) => typeof v === 'string' && isValidMoneyString(v))) {
          throw invalid('Mỗi số tiền trong amounts phải là chuỗi số nguyên không âm');
        }
        return { kind: 'EXACT', amounts };
      }
      case SplitTypeDto.PERCENTAGE: {
        const percents = split.percents ?? {};
        const values = Object.values(percents);
        if (values.length === 0) throw invalid('Kiểu chia PERCENTAGE cần map percents');
        if (!values.every((v) => typeof v === 'number' && Number.isFinite(v) && v >= 0)) {
          throw invalid('Mỗi phần trăm phải là số không âm');
        }
        return { kind: 'PERCENTAGE', percents };
      }
    }
  }

  /**
   * Dựng lại cách chia hiện tại khi người dùng đổi số tiền/người trả mà không gửi split.
   * Chỉ EQUAL và EXACT dựng lại được chính xác từ phần chia đã lưu; PERCENTAGE
   * không lưu đầu vào gốc nên bắt buộc gửi lại split (không đoán, Mục 6.4).
   */
  private currentSplitInput(expense: ExpenseEntity, shares: ExpenseShareEntity[]): SplitInput {
    switch (expense.splitType) {
      case 'EQUAL':
        return { kind: 'EQUAL', participants: shares.map((s) => s.groupMemberId) };
      case 'EXACT':
        return { kind: 'EXACT', amounts: Object.fromEntries(shares.map((s) => [s.groupMemberId, s.amount])) };
      default:
        throw new BusinessException(
          ExpenseErrorCode.INVALID_SPLIT,
          'Đổi số tiền hoặc người trả của khoản chi chia theo phần trăm/suất phải gửi kèm split mới'
        );
    }
  }

  private splitMemberIds(input: SplitInput): string[] {
    switch (input.kind) {
      case 'EQUAL':
        return input.participants;
      case 'EXACT':
        return Object.keys(input.amounts);
      case 'PERCENTAGE':
        return Object.keys(input.percents);
    }
  }

  private toSplitType(kind: SplitTypeDto): SplitType {
    switch (kind) {
      case SplitTypeDto.EQUAL:
        return 'EQUAL';
      case SplitTypeDto.EXACT:
        return 'EXACT';
      case SplitTypeDto.PERCENTAGE:
        return 'PERCENTAGE';
    }
  }

  private async saveShares(expenseId: string, shares: Record<string, MoneyString>): Promise<ExpenseShareEntity[]> {
    return this.shareRepo.save(
      Object.entries(shares).map(([groupMemberId, amount]) =>
        this.shareRepo.create({ expenseId, groupMemberId, amount })
      )
    );
  }

  /** ĐT-01/ĐT-02: ai cần đồng thuận, người tạo đồng thuận sẵn. Gọi TRƯỚC khi lưu để biết trạng thái ban đầu. */
  private async planApprovals(
    groupId: string,
    shares: Record<string, MoneyString>,
    payerMemberId: string,
    actorUserId: string
  ): Promise<Record<string, ApprovalDecision>> {
    const creator = await this.groupsService.getMembership(groupId, actorUserId);
    return initialDecisions(requiredApprovers(shares, payerMemberId), creator?.id ?? null);
  }

  /** Thay toàn bộ dòng đồng thuận của khoản chi (tạo mới, hoặc sửa tiền/chia/người trả — ĐT-07). */
  private async replaceApprovals(
    expenseId: string,
    decisions: Record<string, ApprovalDecision>
  ): Promise<ExpenseApprovalEntity[]> {
    await this.approvalRepo.delete({ expenseId });
    const now = new Date();
    return this.approvalRepo.save(
      Object.entries(decisions).map(([groupMemberId, decision]) =>
        this.approvalRepo.create({
          expenseId,
          groupMemberId,
          decision,
          reason: null,
          decidedAt: decision === 'APPROVED' ? now : null
        })
      )
    );
  }

  private async approvalsOf(expenseIds: string[]): Promise<ExpenseApprovalEntity[]> {
    if (expenseIds.length === 0) return [];
    return this.approvalRepo.find({ where: { expenseId: In(expenseIds) }, order: { groupMemberId: 'ASC' } });
  }

  private toLedgerData(e: ExpenseEntity, shares: ExpenseShareEntity[]): Record<string, unknown> {
    return {
      id: e.id,
      title: e.title,
      categoryId: e.categoryId,
      paidByMemberId: e.paidByMemberId,
      createdBy: e.createdBy,
      amount: e.amount,
      splitType: e.splitType,
      status: e.status,
      version: e.version,
      spentAt: e.spentAt.toISOString(),
      shares: shares.map((s) => ({ groupMemberId: s.groupMemberId, amount: s.amount }))
    };
  }

  private toResponse(
    e: ExpenseEntity,
    shares: ExpenseShareEntity[],
    approvals: ExpenseApprovalEntity[]
  ): ExpenseResponseDto {
    return {
      id: e.id,
      groupId: e.groupId,
      title: e.title,
      description: e.description,
      amount: e.amount,
      paidByMemberId: e.paidByMemberId,
      createdByUserId: e.createdBy,
      spentAt: e.spentAt,
      categoryId: e.categoryId,
      receiptUrl: e.receiptUrl,
      status: e.status,
      splitType: e.splitType as SplitTypeDto,
      version: e.version,
      shares: shares.map((s) => ({ groupMemberId: s.groupMemberId, amount: s.amount })),
      approvals: approvals.map((a) => ({
        memberId: a.groupMemberId,
        decision: a.decision,
        reason: a.reason,
        decidedAt: a.decidedAt
      })),
      createdAt: e.createdAt,
      updatedAt: e.updatedAt
    };
  }

  private async findIdempotentResult(key: string, userId: string, groupId: string): Promise<ExpenseResponseDto | null> {
    const row = await this.idempotencyRepo.findOne({ where: { key } });
    if (!row) return null;
    if (row.userId !== userId || row.groupId !== groupId || row.targetType !== 'EXPENSE' || !row.targetId) {
      throw new BusinessException(
        ExpenseErrorCode.IDEMPOTENCY_KEY_REUSED,
        'Khóa chống trùng đã được dùng cho một thao tác khác',
        HttpStatus.CONFLICT
      );
    }
    const expense = await this.expenseRepo.findOneOrFail({ where: { id: row.targetId }, relations: ['shares'] });
    if (expense.groupId !== groupId || !(await this.groupsService.getMembership(expense.groupId, userId))) {
      throw this.notFound();
    }
    return this.toResponse(expense, expense.shares ?? [], await this.approvalsOf([expense.id]));
  }

  private assertIdempotencyKeyFormat(key: string): void {
    if (key.length === 0 || key.length > 128) {
      throw new BusinessException(
        ExpenseErrorCode.INVALID_IDEMPOTENCY_KEY,
        'Idempotency-Key phải dài từ 1 đến 128 ký tự'
      );
    }
  }

  /**
   * Khóa của một thao tác sửa/xóa/ghi nhật ký đã ghi trước đó? Khóa thuộc người khác, thao tác khác
   * hoặc khoản chi khác → 409 (G3-8, Mục 3.2).
   */
  private async findIdempotentChange(
    key: string,
    userId: string,
    expenseId: string,
    targetType: ExpenseChangeKeyType
  ): Promise<boolean> {
    const row = await this.idempotencyRepo.findOne({ where: { key } });
    if (!row) return false;
    if (row.userId !== userId || row.targetType !== targetType || row.targetId !== expenseId) {
      throw new BusinessException(
        ExpenseErrorCode.IDEMPOTENCY_KEY_REUSED,
        'Khóa chống trùng đã được dùng cho một thao tác khác',
        HttpStatus.CONFLICT
      );
    }
    return true;
  }

  /** Ghi cùng transaction với thao tác: request bị từ chối rollback luôn khóa, gửi lại cùng khóa vẫn được xử lý. */
  private async saveIdempotencyKey(
    key: string,
    userId: string,
    expense: ExpenseEntity,
    targetType: ExpenseChangeKeyType
  ): Promise<void> {
    await this.idempotencyRepo.insert({ key, userId, groupId: expense.groupId, targetType, targetId: expense.id });
  }

  private isIdempotencyKeyConflict(error: unknown): boolean {
    if (!(error instanceof QueryFailedError)) return false;
    const driver = error.driverError as { code?: string; constraint?: string } | undefined;
    return driver?.code === '23505' && driver.constraint === 'UQ_idempotency_keys_key';
  }

  /**
   * Người tham gia chia (trừ người tạo) nhận EXPENSE_CREATED. Nếu người tạo ghi hộ người khác trả tiền
   * thì người trả nhận EXPENSE_PAID_BY_YOU THAY CHO EXPENSE_CREATED — không nhận cả hai cho một khoản chi.
   * Mọi truy vấn phụ nằm trong thunk nên lỗi ở đây không chạm tới nghiệp vụ (QĐ-14).
   */
  private notifyExpenseCreated(actorUserId: string, expense: ExpenseEntity, shareMemberIds: string[]): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(expense.groupId);
      const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
      const data = { type: 'EXPENSE_CREATED', groupId: expense.groupId, expenseId: expense.id };
      const summary = `${expense.title} · ${formatVnd(expense.amount)}`;

      const payerUserId = userOfMember.get(expense.paidByMemberId);
      const payerToNotify = payerUserId && payerUserId !== actorUserId ? payerUserId : null;
      const participants = shareMemberIds
        .map((memberId) => userOfMember.get(memberId))
        .filter((userId) => userId && userId !== actorUserId && userId !== payerToNotify);

      const inputs: EnqueueInput[] = [];
      if (participants.length > 0) {
        inputs.push({
          type: 'EXPENSE_CREATED',
          recipientIds: participants,
          title: expense.status === 'ACTIVE' ? 'Khoản chi mới' : 'Khoản chi mới cần bạn đồng thuận',
          body: summary,
          data
        });
      }
      if (payerToNotify) {
        inputs.push({
          type: 'EXPENSE_PAID_BY_YOU',
          recipientIds: [payerToNotify],
          title:
            expense.status === 'ACTIVE'
              ? 'Có người ghi bạn đã trả tiền'
              : 'Có người ghi bạn đã trả tiền — cần bạn xác nhận',
          body: summary,
          data
        });
      }
      return inputs;
    });
  }

  /**
   * Người có phần trong khoản chi và người trả (trừ người sửa) nhận EXPENSE_UPDATED. Loại này TẮT ĐƯỢC
   * (spec Mục 6.6): sửa nhiều lần sinh nhiều thông báo, người nhận phải có quyền từ chối.
   * Mọi lần sửa đều thông báo, kể cả chỉ đổi mô tả — chưa có giới hạn tần suất.
   */
  private notifyExpenseUpdated(
    actorUserId: string,
    expense: ExpenseEntity,
    shares: ExpenseShareEntity[],
    touchesBalance: boolean
  ): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(expense.groupId);
      const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
      const memberIds = new Set([expense.paidByMemberId, ...shares.map((s) => s.groupMemberId)]);
      const recipients = [...memberIds]
        .map((id) => userOfMember.get(id))
        .filter((userId) => userId && userId !== actorUserId);
      if (recipients.length === 0) return [];
      return [
        {
          type: 'EXPENSE_UPDATED' as const,
          recipientIds: recipients,
          title:
            touchesBalance && expense.status !== 'ACTIVE'
              ? 'Khoản chi đã sửa — cần bạn đồng thuận lại'
              : 'Khoản chi đã được sửa',
          body: `${expense.title} · ${formatVnd(expense.amount)}`,
          data: { type: 'EXPENSE_UPDATED', groupId: expense.groupId, expenseId: expense.id }
        }
      ];
    });
  }

  /** Người tạo nhận EXPENSE_REJECTED (kèm lý do) khi bị từ chối, EXPENSE_APPROVED khi khoản chi vừa đủ đồng thuận. */
  private notifyDecision(
    actorUserId: string,
    expense: ExpenseEntity,
    decision: 'APPROVED' | 'REJECTED',
    reason: string | null,
    statusBefore: string
  ): void {
    if (expense.createdBy === actorUserId) return;
    const becameActive = expense.status === 'ACTIVE' && statusBefore !== 'ACTIVE';
    if (decision === 'APPROVED' && !becameActive) return;
    this.notificationsService.notifyAfterCommit(async () => {
      const [actor] = await this.expenseRepo.query<{ username: string }[]>(`SELECT username FROM users WHERE id = $1`, [
        actorUserId
      ]);
      const actorName = actor?.username ?? 'Một thành viên';
      const summary = `${expense.title} · ${formatVnd(expense.amount)}`;
      const type = decision === 'REJECTED' ? ('EXPENSE_REJECTED' as const) : ('EXPENSE_APPROVED' as const);
      return [
        {
          type,
          recipientIds: [expense.createdBy],
          title: decision === 'REJECTED' ? 'Khoản chi bị từ chối' : 'Khoản chi đã đủ đồng thuận',
          body: decision === 'REJECTED' ? `${actorName}: “${reason}” — ${summary}` : summary,
          data: { type, groupId: expense.groupId, expenseId: expense.id }
        }
      ];
    });
  }
}
