import { ForbiddenException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, QueryFailedError, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { formatMoney, MoneyString, parseMoney } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerTargetType } from 'src/modules/ledger/constants/ledger-target-type.constant';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { qrPayeeAccount } from 'src/modules/payments/vietqr';
import { UsersService } from 'src/modules/users/users.service';
import { SettlementErrorCode } from './constants/settlement-error-code.constant';
import { CreateSettlementDto } from './dto/create-settlement.dto';
import { SettlementEntity } from './entities/settlement.entity';
import {
  evaluateTransition,
  maxPayableAmount,
  rolesOf,
  SettlementAction,
  SettlementActionSource,
  SettlementStatus,
  TransitionResult
} from './settlement-rules';

type CreateKind = 'manual' | 'request' | 'pay';

type SettlementNoticeType = 'SETTLEMENT_AWAITING_CONFIRMATION' | 'SETTLEMENT_CONFIRMED' | 'SETTLEMENT_REJECTED';

const SETTLEMENT_NOTICE_TITLE: Record<SettlementNoticeType, string> = {
  SETTLEMENT_AWAITING_CONFIRMATION: 'Có người báo đã chuyển tiền cho bạn',
  SETTLEMENT_CONFIRMED: 'Thanh toán đã được xác nhận',
  SETTLEMENT_REJECTED: 'Thanh toán bị từ chối'
};

@Injectable()
export class SettlementsService {
  constructor(
    @InjectRepository(SettlementEntity) private readonly settlementRepo: Repository<SettlementEntity>,
    private readonly groupsService: GroupsService,
    private readonly balancesService: BalancesService,
    private readonly expensesService: ExpensesService,
    private readonly ledgerService: LedgerService,
    private readonly notificationsService: NotificationsService,
    private readonly usersService: UsersService
  ) {}

  /** Người trả bấm "Tôi đã chuyển" — tạo thẳng dòng AWAITING_CONFIRMATION. */
  @Transactional()
  createManual(membership: GroupMemberEntity, dto: CreateSettlementDto): Promise<SettlementEntity> {
    return this.create(membership, dto, 'manual');
  }

  /**
   * [TẠM ĐÓNG] createRequest (Yêu cầu thanh toán tay):
   * Tạm đóng do bản chất yêu cầu thanh toán tay là đòi nợ cá nhân (P2P), không liên quan đến
   * số dư và các khoản chi chung của nhóm. Nếu để trong settlements sẽ gây xung đột với thanh toán
   * đề xuất và gây đảo nợ khi cả hai cùng thực hiện.
   * Xem chi tiết các phương án thiết kế tương lai tại SettlementsController.
   */
  // @Transactional()
  // createRequest(membership: GroupMemberEntity, dto: CreateSettlementDto): Promise<SettlementEntity> {
  //   return this.create(membership, dto, 'request');
  // }

  /** Người trả tự khởi tạo để thanh toán qua QR — dòng PENDING, chính mình là người trả. */
  @Transactional()
  createSelfPay(membership: GroupMemberEntity, dto: CreateSettlementDto): Promise<SettlementEntity> {
    return this.create(membership, dto, 'pay');
  }

  private async create(
    membership: GroupMemberEntity,
    dto: CreateSettlementDto,
    kind: CreateKind
  ): Promise<SettlementEntity> {
    const { groupId } = membership;
    await this.groupsService.assertGroupWritable(groupId);

    const amount = this.parsePositiveAmount(dto.amount);
    await this.assertCounterparty(membership, dto.toMemberId);

    const payerMemberId = kind === 'request' ? dto.toMemberId : membership.id;
    const payeeMemberId = kind === 'request' ? membership.id : dto.toMemberId;

    await this.assertNoOpenSettlement(groupId, payerMemberId, payeeMemberId);
    await this.assertWithinLimit(groupId, payerMemberId, payeeMemberId, amount);
    if (kind === 'pay') await this.assertPayeeCanReceiveQr(groupId, payeeMemberId);

    const saved = await this.saveNewSettlement(
      this.settlementRepo.create({
        groupId,
        payerMemberId,
        payeeMemberId,
        amount: dto.amount,
        paymentMethod: 'MANUAL',
        status: kind === 'manual' ? 'AWAITING_CONFIRMATION' : 'PENDING',
        createdByMemberId: membership.id,
        confirmedAt: null
      })
    );

    // Chỉ lời khai "tôi đã trả" mới đáng vào nhật ký. Mở màn QR (PENDING) chưa có tiền nào đi, có thể bỏ dở
    // hoặc hết hạn — ai tạo, lúc nào, bao nhiêu vẫn còn trong chính bảng settlements.
    if (kind === 'manual') {
      this.ledgerService.appendAfterCommit({
        groupId,
        actorUserId: membership.userId,
        action: LedgerEntryType.SETTLEMENT_CREATED,
        targetType: LedgerTargetType.SETTLEMENT,
        targetId: saved.id,
        afterData: this.toLedgerData(saved)
      });
      // Người trả vừa báo "tôi đã chuyển" → người nhận là người đang chờ. Dòng PENDING (mở màn QR) thì chưa ai chờ.
      this.notifySettlement('SETTLEMENT_AWAITING_CONFIRMATION', saved, 'PAYEE');
    }

    return saved;
  }

  /** Người trả của một yêu cầu PENDING bấm "Tôi đã chuyển". */
  @Transactional()
  markPaid(settlementId: string, actorUserId: string): Promise<SettlementEntity> {
    return this.applyTransition(settlementId, actorUserId, 'MARK_PAID', LedgerEntryType.SETTLEMENT_MARKED_PAID);
  }

  @Transactional()
  decline(settlementId: string, actorUserId: string): Promise<SettlementEntity> {
    return this.applyTransition(settlementId, actorUserId, 'DECLINE', LedgerEntryType.SETTLEMENT_DECLINED);
  }

  @Transactional()
  cancel(settlementId: string, actorUserId: string): Promise<SettlementEntity> {
    return this.applyTransition(settlementId, actorUserId, 'CANCEL', LedgerEntryType.SETTLEMENT_CANCELLED);
  }

  /** Người nhận bấm "Xác nhận đã nhận" — kiểm quyền rồi hoàn tất, cùng một transaction. */
  @Transactional()
  async confirm(settlementId: string, actorUserId: string): Promise<SettlementEntity> {
    const { settlement, membership } = await this.loadForWrite(settlementId, actorUserId);
    await this.groupsService.assertGroupWritable(settlement.groupId);

    this.assertTransitionOk(evaluateTransition('CONFIRM', settlement.status, rolesOf(settlement, membership.id)));

    return this.completeSettlement(settlementId, null, actorUserId, 'USER_CLAIM');
  }

  /**
   * Hoàn tất một thanh toán. Dùng chung cho `confirm` (đường thủ công) và đối soát ngân hàng
   * (spec cổng lắng nghe, Mục 4.5). Chạy trong transaction của người gọi.
   *
   * QĐ-G: `amount` (số đã yêu cầu) KHÔNG bao giờ bị sửa. Số thực nhận do ngân hàng báo ghi vào
   * `actualAmount`, đúng một lần, ngay lúc này; đường thủ công truyền `null` nên cột để NULL và
   * số dư rơi về `amount`. Không kiểm lại QT-17: tiền đã đến thật.
   *
   * `source` ghi vào nhật ký là bằng chứng đứng sau lần hoàn tất này — lời khai của người nhận
   * hay thông báo ngân hàng thật (Mục 12.6) — bắt buộc truyền, không còn suy ra bằng "có/không
   * có ghi chú" như trước. `ledgerNote` gộp thêm chi tiết khác vào afterData (mã tham chiếu, đã
   * thu hồi hay chưa…); không được đặt lại khoá `source`.
   */
  @Transactional()
  async completeSettlement(
    settlementId: string,
    actualAmount: MoneyString | null,
    actorUserId: string,
    source: SettlementActionSource,
    ledgerNote?: Record<string, unknown>
  ): Promise<SettlementEntity> {
    const settlement = await this.findForUpdate(settlementId);
    if (!settlement) throw new NotFoundException('Không tìm thấy thanh toán');

    const result = evaluateTransition('COMPLETE', settlement.status, new Set<'SYSTEM'>(['SYSTEM']));
    this.assertTransitionOk(result);

    const before = this.toLedgerData(settlement);
    if (actualAmount !== null) {
      settlement.actualAmount = formatMoney(this.parsePositiveAmount(actualAmount));
    }
    settlement.status = result.to;
    settlement.confirmedAt = new Date();
    // Khoá các khoản chi TRƯỚC khi lưu: lưu settlement chạy trigger bump_group_revision khoá dòng groups. Sửa khoản
    // chi thì khoá expenses rồi mới tới groups — đi ngược thứ tự đó là deadlock (40P01) khi hai việc chạy cùng lúc.
    await this.settlementRepo.query(
      `SELECT id FROM expenses WHERE group_id = $1 AND status = 'ACTIVE' ORDER BY id FOR UPDATE`,
      [settlement.groupId]
    );
    const saved = await this.settlementRepo.save(settlement);

    // Cùng transaction: lỗi ở đây thì status ở trên cũng rollback.
    const lockedExpenseCount = await this.expensesService.lockAllActiveExpenses(saved.groupId);

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: LedgerEntryType.SETTLEMENT_CONFIRMED,
      targetType: LedgerTargetType.SETTLEMENT,
      targetId: saved.id,
      beforeData: before,
      afterData: { ...this.toLedgerData(saved), ...ledgerNote, lockedExpenseCount, source }
    });

    // Đặt ở đây (không phải ở `confirm`) để đường đối soát ngân hàng cũng thông báo — một chỗ phủ cả hai đường.
    this.notifySettlement('SETTLEMENT_CONFIRMED', saved, 'PAYER');
    // Xác nhận thủ công thì người nhận vừa tự bấm, báo lại là thừa. Đối soát ngân hàng thì hệ thống tự hoàn tất —
    // người nhận không làm gì nên phải được báo.
    if (source !== 'USER_CLAIM') {
      this.notifySettlement('SETTLEMENT_CONFIRMED', saved, 'PAYEE', 'Bạn đã nhận được tiền thanh toán');
    }

    return saved;
  }

  /**
   * Trục A (spec cổng lắng nghe, Mục 9.2): thông báo TIỀN RA trên máy người trả đẩy
   * PENDING → AWAITING_CONFIRMATION. Không bao giờ COMPLETED và không ghi `actualAmount` —
   * nó biết tiền đã đi, không biết bao nhiêu đã đến. Chạy trong transaction của người gọi.
   *
   * Chỗ gọi duy nhất là đối soát ngân hàng, nên `source: 'BANK_NOTIFICATION'` gắn cứng (Mục
   * 12.6) — khác `markPaid` (người trả tự bấm, qua `applyTransition`).
   */
  @Transactional()
  async markPaidBySystem(
    settlementId: string,
    actorUserId: string,
    ledgerNote?: Record<string, unknown>
  ): Promise<SettlementEntity> {
    const settlement = await this.findForUpdate(settlementId);
    if (!settlement) throw new NotFoundException('Không tìm thấy thanh toán');

    const result = evaluateTransition('MARK_PAID', settlement.status, new Set<'SYSTEM'>(['SYSTEM']));
    this.assertTransitionOk(result);

    const before = this.toLedgerData(settlement);
    settlement.status = result.to;
    const saved = await this.settlementRepo.save(settlement);

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: LedgerEntryType.SETTLEMENT_MARKED_PAID,
      targetType: LedgerTargetType.SETTLEMENT,
      targetId: saved.id,
      beforeData: before,
      afterData: { ...this.toLedgerData(saved), ...ledgerNote, source: 'BANK_NOTIFICATION' }
    });
    // Ngân hàng báo tiền đã ra khỏi tài khoản người trả → người nhận cần biết để chờ/xác nhận.
    this.notifySettlement('SETTLEMENT_AWAITING_CONFIRMATION', saved, 'PAYEE');
    return saved;
  }

  /**
   * Khoá dòng (SELECT … FOR UPDATE) cho đối soát ngân hàng — không kiểm thành viên như
   * `loadForWrite`, vì người gọi tự kiểm chủ thiết bị bên trong cùng khoá. TypeORM ném lỗi
   * nếu gọi ngoài transaction, nên luôn gọi bên trong một `@Transactional()`.
   */
  findForUpdate(settlementId: string): Promise<SettlementEntity | null> {
    return this.settlementRepo.findOne({ where: { id: settlementId }, lock: { mode: 'pessimistic_write' } });
  }

  /**
   * Đổi `payment_method` sang `GATEWAY` khi sinh mã VietQR cho một yêu cầu (spec Mục 7.5:
   * "payment_method của yêu cầu mới tạo là MANUAL; cổng thanh toán đổi sang GATEWAY khi
   * sinh PAYMENT_INTENT"). Chỉ đổi metadata hiển thị, không phải chuyển trạng thái —
   * không qua `evaluateTransition`, không ghi nhật ký.
   */
  async markAsGatewayPayment(settlementId: string): Promise<void> {
    await this.settlementRepo.update({ id: settlementId }, { paymentMethod: 'GATEWAY' });
  }

  list(membership: GroupMemberEntity, status?: SettlementStatus): Promise<SettlementEntity[]> {
    return this.settlementRepo.find({
      where: { groupId: membership.groupId, ...(status ? { status } : {}) },
      order: { createdAt: 'DESC' }
    });
  }

  /** Người ngoài nhóm nhận 404 để không lộ sự tồn tại của dòng thanh toán. */
  async get(settlementId: string, actorUserId: string): Promise<SettlementEntity> {
    const settlement = await this.settlementRepo.findOne({ where: { id: settlementId } });
    if (!settlement || !(await this.groupsService.getMembership(settlement.groupId, actorUserId))) {
      throw new NotFoundException('Không tìm thấy thanh toán');
    }
    return settlement;
  }

  /** Khóa dòng (SELECT ... FOR UPDATE) để hai thao tác đồng thời chỉ một cái thành công. */
  private async loadForWrite(
    settlementId: string,
    actorUserId: string
  ): Promise<{ settlement: SettlementEntity; membership: GroupMemberEntity }> {
    const settlement = await this.settlementRepo.findOne({
      where: { id: settlementId },
      lock: { mode: 'pessimistic_write' }
    });
    const membership = settlement ? await this.groupsService.getMembership(settlement.groupId, actorUserId) : null;
    if (!settlement || !membership) throw new NotFoundException('Không tìm thấy thanh toán');
    return { settlement, membership };
  }

  private async applyTransition(
    settlementId: string,
    actorUserId: string,
    action: Extract<SettlementAction, 'MARK_PAID' | 'DECLINE' | 'CANCEL'>,
    ledgerAction: LedgerEntryType
  ): Promise<SettlementEntity> {
    const { settlement, membership } = await this.loadForWrite(settlementId, actorUserId);
    await this.groupsService.assertGroupWritable(settlement.groupId);

    const result = evaluateTransition(action, settlement.status, rolesOf(settlement, membership.id));
    this.assertTransitionOk(result);

    const before = this.toLedgerData(settlement);
    settlement.status = result.to;
    const saved = await this.settlementRepo.save(settlement);

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: ledgerAction,
      targetType: LedgerTargetType.SETTLEMENT,
      targetId: saved.id,
      beforeData: before,
      // Chỉ MARK_PAID có đường hệ thống song song (markPaidBySystem); qua applyTransition luôn là
      // người tự bấm — gắn nhãn để mọi dòng SETTLEMENT_MARKED_PAID/DECLINED/CANCELLED nhất quán (Mục 12.6).
      afterData: { ...this.toLedgerData(saved), source: 'USER_CLAIM' }
    });

    // Gửi cho ĐỐI PHƯƠNG của người thao tác. cancel không thông báo.
    const counterpart = membership.id === saved.payerMemberId ? 'PAYEE' : 'PAYER';
    if (action === 'MARK_PAID') this.notifySettlement('SETTLEMENT_AWAITING_CONFIRMATION', saved, 'PAYEE');
    else if (action === 'DECLINE') this.notifySettlement('SETTLEMENT_REJECTED', saved, counterpart);
    return saved;
  }

  /** Mọi tra cứu (thành viên → người dùng) nằm trong thunk để lỗi ở đây không chạm tới nghiệp vụ (QĐ-14). */
  private notifySettlement(
    type: SettlementNoticeType,
    settlement: SettlementEntity,
    to: 'PAYER' | 'PAYEE',
    title = SETTLEMENT_NOTICE_TITLE[type]
  ): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(settlement.groupId);
      const memberId = to === 'PAYER' ? settlement.payerMemberId : settlement.payeeMemberId;
      const recipient = members.find((m) => m.id === memberId)?.userId;
      if (!recipient) return []; // người nhận đã rời nhóm — không có ai để báo
      return [
        {
          type,
          recipientIds: [recipient],
          title,
          // QĐ-G: số tiền thật đã đến nằm ở actualAmount; amount là số đã yêu cầu và không bao giờ bị sửa.
          body: formatVnd(settlement.actualAmount ?? settlement.amount),
          data: { type, groupId: settlement.groupId, settlementId: settlement.id }
        }
      ];
    });
  }

  /**
   * Vừa kiểm vừa thu hẹp kiểu `result` về nhánh `ok: true`. Dùng `'reason' in result`
   * thay vì `!result.ok` vì tsconfig của repo tắt `strictNullChecks` — khi đó TypeScript
   * không thu hẹp được discriminated union theo thuộc tính boolean (`ok`), nhưng vẫn thu
   * hẹp đúng theo toán tử `in`.
   */
  private assertTransitionOk(result: TransitionResult): asserts result is Extract<TransitionResult, { ok: true }> {
    if ('reason' in result) {
      throw result.reason === 'FORBIDDEN'
        ? new ForbiddenException('Bạn không có quyền thực hiện thao tác này trên thanh toán này')
        : new BusinessException(
            SettlementErrorCode.INVALID_TRANSITION,
            'Thanh toán đang ở trạng thái không cho phép thao tác này',
            HttpStatus.CONFLICT
          );
    }
  }

  /** DTO đã kiểm định dạng MoneyString; ở đây chặn thêm số 0. */
  private parsePositiveAmount(raw: string): bigint {
    const amount = parseMoney(raw);
    if (amount <= 0n) {
      throw new BusinessException(SettlementErrorCode.INVALID_SETTLEMENT_AMOUNT, 'Số tiền phải lớn hơn 0');
    }
    return amount;
  }

  /**
   * Dòng PENDING của luồng QR chỉ có nghĩa khi sinh được mã. Không chặn ở đây thì dòng vẫn được tạo, màn QR mới
   * báo lỗi, và dòng mồ côi đó giữ chỗ "một thanh toán đang mở mỗi cặp" (QT-18) cho tới khi có người hủy tay.
   */
  private async assertPayeeCanReceiveQr(groupId: string, payeeMemberId: string): Promise<void> {
    const payee = (await this.groupsService.getActiveMembers(groupId)).find((m) => m.id === payeeMemberId);
    if (!payee) return; // assertCounterparty đã kiểm người nhận còn trong nhóm
    qrPayeeAccount(await this.usersService.getPayoutAccount(payee.userId));
  }

  private async assertCounterparty(membership: GroupMemberEntity, toMemberId: string): Promise<void> {
    if (toMemberId === membership.id) {
      throw new BusinessException(SettlementErrorCode.INVALID_COUNTERPARTY, 'Không thể tạo thanh toán cho chính mình');
    }
    const members = await this.groupsService.getActiveMembers(membership.groupId);
    if (!members.some((m) => m.id === toMemberId)) {
      throw new BusinessException(
        SettlementErrorCode.INVALID_COUNTERPARTY,
        'Người này không phải thành viên đang hoạt động của nhóm'
      );
    }
  }

  /**
   * QT-18: mỗi cặp thành viên chỉ có MỘT thanh toán đang mở (PENDING hoặc AWAITING_CONFIRMATION), áp dụng cho
   * mọi cách tạo — nếu không, bấm "Tôi đã chuyển" nhiều lần sẽ đẻ nhiều dòng chờ xác nhận trùng nhau.
   * Lớp kiểm trước để báo lỗi rõ; lớp cuối (hai request chạy đua) là index UQ_settlements_pending_pair,
   * phủ cả hai trạng thái (migration 1757700051000), bắt 23505 ở saveNewSettlement.
   *
   * Ngoại lệ: PENDING chỉ là "đã mở mã QR", chưa ai khai đã chuyển. Mã đã hết hạn (hoặc chưa từng sinh)
   * thì hủy dòng đó để cặp không bị khóa mãi khi người mở bỏ dở; mã còn hạn thì người mở có thể đang
   * chuyển, nên chặn và báo số phút phải chờ. Khoá dòng để không đè lên markPaid đang chạy song song.
   * ponytail: ai lưu ảnh QR rồi chuyển sau khi dòng đã hủy thì đối soát gắn SETTLEMENT_ALREADY_FINAL,
   * số dư không tự cập nhật — hai bên tự xử lý (chấp nhận, ca hiếm).
   */
  private async assertNoOpenSettlement(groupId: string, memberA: string, memberB: string): Promise<void> {
    const status = In(['PENDING', 'AWAITING_CONFIRMATION']);
    const existing = await this.settlementRepo.findOne({
      where: [
        { groupId, status, payerMemberId: memberA, payeeMemberId: memberB },
        { groupId, status, payerMemberId: memberB, payeeMemberId: memberA }
      ],
      lock: { mode: 'pessimistic_write' }
    });
    if (existing?.status === 'PENDING') {
      const [live] = await this.settlementRepo.query<{ minutes: number }[]>(
        `SELECT ceil(extract(epoch FROM expires_at - now()) / 60)::int AS minutes
         FROM payment_intents WHERE settlement_id = $1 AND revoked_at IS NULL AND expires_at > now()`,
        [existing.id]
      );
      if (live) {
        throw new BusinessException(
          SettlementErrorCode.PAYMENT_QR_ACTIVE,
          `Đang có mã QR thanh toán còn hiệu lực giữa hai người. Thử lại sau ${live.minutes} phút.`,
          HttpStatus.CONFLICT,
          { retryAfterMinutes: live.minutes }
        );
      }
      const result = evaluateTransition('CANCEL', existing.status, new Set<'SYSTEM'>(['SYSTEM']));
      this.assertTransitionOk(result);
      existing.status = result.to;
      await this.settlementRepo.save(existing);
      return;
    }
    if (existing) {
      throw new BusinessException(
        SettlementErrorCode.PENDING_REQUEST_EXISTS,
        'Hai thành viên này đang có một thanh toán chưa xử lý xong. Mỗi cặp chỉ được một thanh toán đang chờ.',
        HttpStatus.CONFLICT
      );
    }
  }

  /**
   * QT-17: kiểm một lần lúc tạo, số dư lấy trực tiếp (không dùng bản đã pull). Thanh toán đang mở (PENDING /
   * AWAITING_CONFIRMATION, với cặp khác) tính như đã hoàn tất — không thì người trả đang chờ xác nhận với người
   * này vẫn tạo được thanh toán thứ hai cho người khác, cộng lại trả lố và đẩy người nhận sang thành nợ.
   */
  private async assertWithinLimit(
    groupId: string,
    payerMemberId: string,
    payeeMemberId: string,
    amount: bigint
  ): Promise<void> {
    const balances = await this.balancesService.getBalances(groupId);
    const open = await this.settlementRepo.find({
      where: { groupId, status: In(['PENDING', 'AWAITING_CONFIRMATION']) }
    });
    const effective = (memberId: string): bigint =>
      open.reduce(
        (sum, s) =>
          sum +
          (s.payerMemberId === memberId ? parseMoney(s.amount) : 0n) -
          (s.payeeMemberId === memberId ? parseMoney(s.amount) : 0n),
        parseMoney(balances[memberId] ?? '0', { allowNegative: true })
      );
    const max = maxPayableAmount(effective(payerMemberId), effective(payeeMemberId));
    if (amount > max) {
      throw new BusinessException(
        SettlementErrorCode.AMOUNT_EXCEEDS_LIMIT,
        max === 0n
          ? 'Người trả đang không nợ nhóm khoản nào đối với người nhận này. Nếu có chi phí phát sinh, hãy tạo khoản chi mới.'
          : `Số tiền vượt mức tối đa có thể thanh toán (${max.toString()})`,
        HttpStatus.BAD_REQUEST,
        { max: max.toString() }
      );
    }
  }

  private async saveNewSettlement(entity: SettlementEntity): Promise<SettlementEntity> {
    try {
      return await this.settlementRepo.save(entity);
    } catch (error) {
      if (this.isUniqueViolation(error)) {
        throw new BusinessException(
          SettlementErrorCode.PENDING_REQUEST_EXISTS,
          'Cặp thành viên này đang có một yêu cầu thanh toán chưa xử lý',
          HttpStatus.CONFLICT
        );
      }
      throw error;
    }
  }

  private isUniqueViolation(error: unknown): boolean {
    return error instanceof QueryFailedError && (error.driverError as { code?: string } | undefined)?.code === '23505';
  }

  private toLedgerData(s: SettlementEntity): Record<string, unknown> {
    return {
      status: s.status,
      amount: s.amount,
      actualAmount: s.actualAmount,
      payerMemberId: s.payerMemberId,
      payeeMemberId: s.payeeMemberId,
      paymentMethod: s.paymentMethod
    };
  }
}
