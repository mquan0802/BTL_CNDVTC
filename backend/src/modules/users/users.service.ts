import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { isAdminEmail } from '../admin/is-admin-email';
import { UserEntity } from '../auth/entities/user.entity';
import { FRESH_KYC_WINDOW_MS, toBankAccountName } from '../identity/identity.logic';
import { IdentityService } from '../identity/identity.service';
import { NotificationsService } from '../notifications/notifications.service';
import { BankRuleEntity } from '../payments/entities/bank-rule.entity';
import { VIETQR_BANKS, VietQrBank } from './constants/vietqr-banks.constant';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpsertPayoutAccountDto } from './dto/upsert-payout-account.dto';
import type { OwnProfile, PayoutAccount, UserSummary } from './interfaces';

@Injectable()
export class UsersService {
  constructor(
    @InjectRepository(UserEntity)
    private readonly userRepo: Repository<UserEntity>,
    @InjectRepository(BankRuleEntity)
    private readonly bankRuleRepo: Repository<BankRuleEntity>,
    private readonly identityService: IdentityService,
    private readonly notificationsService: NotificationsService
  ) {}

  async getOwnProfile(userId: string): Promise<OwnProfile> {
    const user = await this.findUserOrThrow(userId);
    return this.toOwnProfile(user);
  }

  async updateOwnProfile(userId: string, dto: UpdateProfileDto): Promise<OwnProfile> {
    const user = await this.findUserOrThrow(userId);

    if (dto.displayName !== undefined) {
      user.username = dto.displayName;
    }
    if (dto.avatarUrl !== undefined) {
      user.avatarUrl = dto.avatarUrl;
    }

    return this.toOwnProfile(await this.userRepo.save(user));
  }

  async getPublicProfile(userId: string): Promise<UserSummary> {
    const user = await this.findUserOrThrow(userId);
    return this.toSummary(user);
  }

  /**
   * eKYC EK-02 (thiết kế mục 4.2): chỉ tài khoản đã xác minh danh tính mới khai báo được; tên chủ tài khoản phải
   * khớp họ tên trên CCCD; đổi sang số/ngân hàng khác phải quét mặt xác nhận (`stepUpToken`), trừ lần khai báo
   * đầu tiên ngay sau eKYC. Đổi xong thì thu hồi mọi QR còn trỏ vào số cũ và báo cho chủ tài khoản.
   */
  async upsertPayoutAccount(userId: string, dto: UpsertPayoutAccountDto, stepUpToken?: string): Promise<PayoutAccount> {
    if (!(await this.configuredBankCodes()).has(dto.bankCode)) {
      throw new BusinessException(
        'BANK_NOT_CONFIGURED',
        'Ngân hàng này chưa được cấu hình đọc thông báo, hãy chọn ngân hàng khác',
        HttpStatus.BAD_REQUEST
      );
    }
    const user = await this.findUserOrThrow(userId);
    if (user.kycStatus !== 'VERIFIED' || !user.legalName) throw this.identityService.kycRequired();
    const accountName = toBankAccountName(dto.accountName);
    if (accountName !== toBankAccountName(user.legalName)) {
      throw new BusinessException(
        'ACCOUNT_NAME_MISMATCH',
        `Tên chủ tài khoản phải trùng họ tên trên CCCD: ${toBankAccountName(user.legalName)}`,
        HttpStatus.BAD_REQUEST
      );
    }

    const hadAccount = user.bankCode !== null && user.bankAccountNo !== null;
    const accountChanged = user.bankCode !== dto.bankCode || user.bankAccountNo !== dto.accountNumber;
    const freshKyc = user.kycVerifiedAt !== null && Date.now() - user.kycVerifiedAt.getTime() <= FRESH_KYC_WINDOW_MS;
    if (accountChanged && (hadAccount || !freshKyc)) {
      await this.identityService.assertStepUp(user, 'PAYOUT_CHANGE', stepUpToken);
    }

    user.bankCode = dto.bankCode;
    user.bankAccountNo = dto.accountNumber;
    user.bankAccountName = accountName;
    await this.savePayoutAccount(user, hadAccount && accountChanged);
    return this.toPayoutAccount(user);
  }

  @Transactional()
  private async savePayoutAccount(user: UserEntity, accountChanged: boolean): Promise<void> {
    await this.userRepo.save(user);
    if (!accountChanged) return;
    // Mã QR chứa sẵn số tài khoản người nhận: mã nào còn sống mà trỏ vào số cũ thì người trả sẽ chuyển nhầm chỗ.
    await this.userRepo.query(
      `UPDATE payment_intents pi SET revoked_at = now()
         FROM settlements s JOIN group_members gm ON gm.id = s.payee_member_id
        WHERE pi.settlement_id = s.id AND gm.user_id = $1 AND pi.revoked_at IS NULL`,
      [user.id]
    );
    const masked = `${user.bankCode} ****${user.bankAccountNo.slice(-4)}`;
    this.notificationsService.notifyAfterCommit(() =>
      Promise.resolve([
        {
          type: 'PAYOUT_ACCOUNT_CHANGED' as const,
          recipientIds: [user.id],
          title: 'Tài khoản nhận tiền vừa được đổi',
          body: `Tài khoản nhận tiền của bạn vừa được đổi sang ${masked}. Không phải bạn? Hãy đổi mật khẩu và liên hệ hỗ trợ ngay.`,
          data: { type: 'PAYOUT_ACCOUNT_CHANGED' }
        }
      ])
    );
  }

  async getPayoutAccount(userId: string): Promise<PayoutAccount | null> {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    return user ? this.toPayoutAccount(user) : null;
  }

  /**
   * Bộ chọn ở màn Hồ sơ: chỉ ngân hàng có quy tắc thông báo đang bật — ngân hàng khác app không đọc được
   * thông báo tiền vào, nên thanh toán qua QR sẽ không tự ghi nhận.
   */
  async getBanks(): Promise<VietQrBank[]> {
    const codes = await this.configuredBankCodes();
    return VIETQR_BANKS.filter((bank) => codes.has(bank.code));
  }

  private async configuredBankCodes(): Promise<Set<string>> {
    const rules = await this.bankRuleRepo.find({ select: { bankCode: true }, where: { enabled: true } });
    return new Set(rules.flatMap((rule) => (rule.bankCode ? [rule.bankCode] : [])));
  }

  async findByIds(ids: string[]): Promise<UserSummary[]> {
    if (ids.length === 0) {
      return [];
    }

    const users = await this.userRepo.find({ where: { id: In([...new Set(ids)]) } });
    const byId = new Map(users.map((user) => [user.id, this.toSummary(user)]));
    return ids.flatMap((id) => {
      const user = byId.get(id);
      return user ? [user] : [];
    });
  }

  private async findUserOrThrow(userId: string): Promise<UserEntity> {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('User not found');
    }
    return user;
  }

  private toSummary(user: UserEntity): UserSummary {
    return {
      id: user.id,
      displayName: user.username,
      avatarUrl: user.avatarUrl
    };
  }

  private toOwnProfile(user: UserEntity): OwnProfile {
    return {
      ...this.toSummary(user),
      email: user.email,
      status: user.status,
      isAdmin: isAdminEmail(user.email),
      createdAt: user.createdAt,
      updatedAt: user.updatedAt
    };
  }

  private toPayoutAccount(user: UserEntity): PayoutAccount | null {
    if (!user.bankCode || !user.bankAccountNo || !user.bankAccountName) {
      return null;
    }

    return {
      bankCode: user.bankCode,
      accountNumber: user.bankAccountNo,
      accountName: user.bankAccountName
    };
  }
}
