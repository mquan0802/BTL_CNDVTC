import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, QueryFailedError, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { GroupsService } from 'src/modules/groups/groups.service';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { VIETQR_BANKS } from 'src/modules/users/constants/vietqr-banks.constant';
import { UsersService } from 'src/modules/users/users.service';
import { PaymentErrorCode } from './constants/payment-error-code.constant';
import { PaymentIntentEntity } from './entities/payment-intent.entity';
import { generateReferenceCode } from './reference-code';
import { buildVietQrPayload } from './vietqr';

const MAX_REFCODE_ATTEMPTS = 5;

/** 15 phút — đủ cho một lần quét. Hết hạn chỉ dừng hiển thị QR, không chặn tiền
 * về muộn (spec Mục 6.1 ca 5: nhận tiền thật quan trọng hơn việc đúng hạn). */
const EXPIRES_IN_MS = 15 * 60 * 1000;

/**
 * Sinh mã QR cho luồng "Thanh toán trong hệ thống". Chỉ phần sinh QR — chưa có
 * bộ lắng nghe thông báo ngân hàng tự động đối soát (gói G3-2′ riêng, chưa xây).
 * Người trả vẫn bấm "Tôi đã chuyển" như luồng thủ công hiện có sau khi quét.
 */
@Injectable()
export class PaymentIntentsService {
  constructor(
    @InjectRepository(PaymentIntentEntity) private readonly paymentIntentRepo: Repository<PaymentIntentEntity>,
    private readonly settlementsService: SettlementsService,
    private readonly groupsService: GroupsService,
    private readonly usersService: UsersService
  ) {}

  /**
   * Idempotent theo intent còn hiệu lực (`revokedAt IS NULL`) — gọi lại trả về
   * đúng mã đã tạo, không sinh mã mới. `forceNew = true` (nút "Tạo mã mới" trên
   * app) thu hồi mã đang sống rồi sinh mã khác, dù chưa hết hạn.
   */
  async createOrGet(settlementId: string, actorUserId: string, forceNew = false): Promise<PaymentIntentEntity> {
    const existing = await this.paymentIntentRepo.findOne({ where: { settlementId, revokedAt: IsNull() } });
    if (existing) {
      const expired = existing.expiresAt !== null && existing.expiresAt <= new Date();
      if (!forceNew && !expired) return existing;
      await this.paymentIntentRepo.update({ id: existing.id }, { revokedAt: new Date() });
    }

    const settlement = await this.settlementsService.get(settlementId, actorUserId);

    if (settlement.status !== 'PENDING') {
      throw new BusinessException(
        PaymentErrorCode.INVALID_SETTLEMENT_STATE,
        'Thanh toán không ở trạng thái chờ chuyển tiền'
      );
    }

    const members = await this.groupsService.getActiveMembers(settlement.groupId);
    const payerMember = members.find((m) => m.id === settlement.payerMemberId);
    if (!payerMember || payerMember.userId !== actorUserId) {
      throw new BusinessException(
        PaymentErrorCode.NOT_PAYER,
        'Chỉ người trả mới tạo được mã QR cho thanh toán này',
        HttpStatus.FORBIDDEN
      );
    }

    const payeeMember = members.find((m) => m.id === settlement.payeeMemberId);
    if (!payeeMember) throw new NotFoundException('Không tìm thấy người nhận');

    const payout = await this.usersService.getPayoutAccount(payeeMember.userId);
    if (!payout) {
      throw new BusinessException(
        PaymentErrorCode.PAYEE_PAYOUT_ACCOUNT_MISSING,
        'Người nhận chưa thiết lập tài khoản nhận tiền'
      );
    }

    const bank = VIETQR_BANKS.find((b) => b.code === payout.bankCode);
    if (!bank) {
      throw new BusinessException(
        PaymentErrorCode.UNSUPPORTED_BANK,
        'Ngân hàng của người nhận chưa được hỗ trợ VietQR'
      );
    }

    return this.createWithRetry(settlementId, settlement.amount, bank.bin, payout.accountNumber, payout.accountName);
  }

  /**
   * `ref_code` UNIQUE toàn cục; `settlement_id` UNIQUE chỉ trong các dòng còn
   * hiệu lực (`uq_payment_intents_active`). Đụng `settlement_id` nghĩa là một
   * yêu cầu khác đã thắng cuộc đua tạo mã mới — trả về đúng dòng đó. Đụng
   * `ref_code` (hiếm, 32^6 khả năng) thì sinh mã khác, tối đa vài lần.
   */
  private async createWithRetry(
    settlementId: string,
    amount: string,
    bankBin: string,
    accountNumber: string,
    accountName: string
  ): Promise<PaymentIntentEntity> {
    for (let attempt = 1; attempt <= MAX_REFCODE_ATTEMPTS; attempt++) {
      const refCode = generateReferenceCode();
      const qrPayload = buildVietQrPayload({ bankBin, accountNumber, accountName, amount, referenceCode: refCode });
      try {
        const saved = await this.paymentIntentRepo.save(
          this.paymentIntentRepo.create({
            settlementId,
            refCode,
            qrPayload,
            expiresAt: new Date(Date.now() + EXPIRES_IN_MS)
          })
        );
        // Mục 7.5 spec hệ thống: chỉ đổi khi tạo mới, không đổi lại trên đường idempotent.
        await this.settlementsService.markAsGatewayPayment(settlementId);
        return saved;
      } catch (error) {
        if (!this.isUniqueViolation(error)) throw error;
        const raceWinner = await this.paymentIntentRepo.findOne({ where: { settlementId, revokedAt: IsNull() } });
        if (raceWinner) return raceWinner;
        if (attempt === MAX_REFCODE_ATTEMPTS) throw error;
      }
    }
    throw new Error('Không sinh được mã tham chiếu sau nhiều lần thử');
  }

  private isUniqueViolation(error: unknown): boolean {
    return error instanceof QueryFailedError && (error.driverError as { code?: string } | undefined)?.code === '23505';
  }
}
