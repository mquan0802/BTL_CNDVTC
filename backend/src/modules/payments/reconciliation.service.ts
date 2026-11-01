import { Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { formatMoney } from 'src/common/money';
import { GroupsService } from 'src/modules/groups/groups.service';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { ParsedNotification } from './bank-rule-parser';
import { BankEventFailure, BankEventOutcome } from './constants/bank-event.constant';
import { PaymentIntentEntity } from './entities/payment-intent.entity';
import { WebhookEventEntity } from './entities/webhook-event.entity';

/**
 * Đối soát một sự kiện đã qua ba lớp phòng vệ và đã parse (spec cổng lắng nghe, Mục 4.5, 6.2, 9.2).
 *
 * Một transaction: khoá dòng sự kiện → khoá settlement → kiểm chủ thiết bị → chuyển trạng thái
 * → đánh dấu sự kiện. Thứ tự khoá luôn là sự kiện rồi settlement, nên máy gửi lại và nút Xử lý
 * lại của admin chạy cùng lúc trên cùng một sự kiện thì một cái đợi, vào sau thấy DUPLICATE.
 *
 * Khác SQL minh hoạ ở spec: nhật ký nhóm ghi SAU commit qua `LedgerService.appendAfterCommit`
 * — đúng cơ chế sẵn có trong `SettlementsService`, rollback thì nhật ký cũng không được ghi.
 */
@Injectable()
export class ReconciliationService {
  private readonly logger = new Logger(ReconciliationService.name);

  constructor(
    @InjectRepository(WebhookEventEntity) private readonly webhookEventRepo: Repository<WebhookEventEntity>,
    @InjectRepository(PaymentIntentEntity) private readonly paymentIntentRepo: Repository<PaymentIntentEntity>,
    private readonly settlementsService: SettlementsService,
    private readonly groupsService: GroupsService
  ) {}

  @Transactional()
  async reconcile(eventId: string, parsed: ParsedNotification, deviceUserIds: string[]): Promise<BankEventOutcome> {
    const event = await this.webhookEventRepo.findOne({ where: { id: eventId }, lock: { mode: 'pessimistic_write' } });
    if (event.processedAt !== null) return 'DUPLICATE';

    // Tra theo ref_code KHÔNG lọc hiệu lực: mã đã hết hạn hoặc đã thu hồi vẫn ra đúng settlement (QT-29).
    const intent = await this.paymentIntentRepo.findOne({ where: { refCode: parsed.refCode } });
    if (!intent) return this.finish(eventId, null, BankEventFailure.UNKNOWN_REF_CODE, 'UNKNOWN_REF_CODE');

    const settlement = await this.settlementsService.findForUpdate(intent.settlementId);

    // Kiểm quyền NẰM TRONG khoá (Mục 4.5): kiểm ngoài thì giữa lúc kiểm và lúc ghi trạng thái đã kịp đổi.
    // Bên kỳ vọng phải là MỘT TRONG các tài khoản gắn vào thiết bị (Mục 12.2); tài khoản đó là người thực hiện.
    const expectedMemberId = parsed.direction === 'CREDIT' ? settlement.payeeMemberId : settlement.payerMemberId;
    const actorUserId = await this.findLinkedMember(settlement.groupId, expectedMemberId, deviceUserIds);
    if (!actorUserId) {
      // Dấu hiệu gian lận duy nhất đáng theo dõi (Mục 6.1 ca 4).
      this.logger.warn(
        `Thiết bị của [${deviceUserIds.join(', ')}] báo ${parsed.direction} cho thanh toán ${settlement.id} ` +
          `nhưng không ai là ${parsed.direction === 'CREDIT' ? 'bên nhận' : 'bên trả'}`
      );
      return this.finish(eventId, null, BankEventFailure.NOT_OWNER, 'NOT_OWNER');
    }

    // Chi tiết bổ sung cho afterData — KHÔNG đặt `source` ở đây, hai hàm bên dưới tự gắn
    // 'BANK_NOTIFICATION' (Mục 12.6: nhãn bằng chứng bắt buộc, không suy ra bằng có/không ghi chú).
    const note = { bankEventId: eventId, refCode: parsed.refCode, staleRefCode: isStale(intent) };
    const open = settlement.status === 'PENDING' || settlement.status === 'AWAITING_CONFIRMATION';

    if (parsed.direction === 'CREDIT') {
      if (!open) {
        // QĐ-H: trạng thái cuối không bao giờ đổi. Chắc chắn không có tiền thêm thì chỉ ghi log, và trả
        // DUPLICATE để máy cũng không hiện gì; còn lại để dấu cho màn chi tiết cảnh báo (ca 1, 3).
        const silent = await this.silentLateCredit(event, settlement, parsed.amount);
        if (silent) return this.finish(eventId, new Date(), silent, 'DUPLICATE');
        return this.finish(eventId, null, BankEventFailure.SETTLEMENT_ALREADY_FINAL, 'SETTLEMENT_ALREADY_FINAL');
      }
      await this.settlementsService.completeSettlement(
        settlement.id,
        formatMoney(parsed.amount),
        actorUserId,
        'BANK_NOTIFICATION',
        note
      );
      return this.finish(eventId, new Date(), null, 'COMPLETED');
    }

    // Tiền ra (trục A): không bao giờ COMPLETED, không bao giờ ghi actual_amount (Mục 9.2).
    switch (settlement.status) {
      case 'PENDING':
        await this.settlementsService.markPaidBySystem(settlement.id, actorUserId, note);
        return this.finish(eventId, new Date(), null, 'MARKED_PAID');
      case 'AWAITING_CONFIRMATION':
        return this.finish(eventId, new Date(), null, 'ALREADY_AWAITING');
      case 'COMPLETED':
        // Ca 5 Mục 6.2: đường chạy bình thường khi máy người trả gửi muộn — im lặng, không cảnh báo.
        return this.finish(eventId, new Date(), BankEventFailure.PAIRED_DEBIT_EVENT, 'PAIRED_DEBIT_EVENT');
      default:
        // REJECTED / CANCELLED: tiền đã rời tài khoản cho một yêu cầu đã kết thúc — cảnh báo.
        return this.finish(eventId, null, BankEventFailure.SETTLEMENT_ALREADY_FINAL, 'SETTLEMENT_ALREADY_FINAL');
    }
  }

  /**
   * Mục 6.2: tiền vào muộn mà chắc chắn KHÔNG có đồng nào về thêm. Gọi khi đã khoá settlement, nên hai
   * sự kiện muộn cùng lúc chạy lần lượt và cái sau thấy nhãn của cái trước.
   */
  private async silentLateCredit(
    event: WebhookEventEntity,
    settlement: SettlementEntity,
    amount: bigint
  ): Promise<BankEventFailure | null> {
    // Ca 2: cùng gói, cùng nguyên văn với một sự kiện đã nhận, chỉ khác postedAt — máy bắn lại thông báo
    // cũ. Chỉ so dòng đã qua lớp chống trùng (dòng bị 401 không có khoá, có thể chính là lần thử này).
    // ponytail: so nguyên văn, nên mất tác dụng khi rawText của dòng cũ đã bị dọn (48 giờ sau khi xử lý) —
    // lúc đó rơi về cảnh báo, không mất gì. Giả định thông báo ngân hàng thật có giờ hoặc số dư, để hai
    // lần chuyển thật không trùng nguyên văn — kiểm lại khi có mẫu thật (Phụ lục A).
    const [repost] = await this.webhookEventRepo.query<unknown[]>(
      `SELECT 1 FROM webhook_events
       WHERE id <> $1 AND idempotency_key IS NOT NULL AND ref_code = $2
         AND raw_payload ->> 'pkg' = $3 AND raw_payload ->> 'rawText' = $4
       LIMIT 1`,
      [event.id, event.refCode, event.rawPayload.pkg, event.rawPayload.rawText]
    );
    if (repost) return BankEventFailure.REPOSTED_NOTIFICATION;

    // Ca 4: người nhận bấm xác nhận tay (không có số thực nhận) và đây là bằng chứng ngân hàng ĐẦU TIÊN
    // về sau đó, đúng số tiền. Đã có sự kiện muộn nào khác thì cái này có thể là lần chuyển thứ hai.
    if (settlement.status !== 'COMPLETED' || settlement.actualAmount !== null) return null;
    if (BigInt(settlement.amount) !== amount) return null;
    const [earlier] = await this.webhookEventRepo.query<unknown[]>(
      `SELECT 1 FROM webhook_events
       WHERE id <> $1 AND failure_reason IN ($3, $4)
         AND ref_code IN (SELECT ref_code FROM payment_intents WHERE settlement_id = $2)
       LIMIT 1`,
      [event.id, settlement.id, BankEventFailure.CONFIRMED_BEFORE_BANK, BankEventFailure.SETTLEMENT_ALREADY_FINAL]
    );
    return earlier ? null : BankEventFailure.CONFIRMED_BEFORE_BANK;
  }

  /** Tài khoản gắn vào thiết bị mà là đúng thành viên kỳ vọng. Một máy gắn vài tài khoản nên lặp thẳng. */
  private async findLinkedMember(groupId: string, expectedMemberId: string, userIds: string[]): Promise<string | null> {
    for (const userId of userIds) {
      const membership = await this.groupsService.getMembership(groupId, userId);
      if (membership?.id === expectedMemberId) return userId;
    }
    return null;
  }

  private async finish(
    eventId: string,
    processedAt: Date | null,
    failureReason: BankEventFailure | null,
    outcome: BankEventOutcome
  ): Promise<BankEventOutcome> {
    await this.webhookEventRepo.update({ id: eventId }, { processedAt, failureReason });
    return outcome;
  }
}

/** Mã đã thu hồi hoặc đã quá hạn hiển thị — vẫn đối soát, chỉ ghi chú (QT-29). */
function isStale(intent: PaymentIntentEntity): boolean {
  return intent.revokedAt !== null || (intent.expiresAt !== null && intent.expiresAt <= new Date());
}
