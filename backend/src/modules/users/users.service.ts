import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { isAdminEmail } from '../admin/is-admin-email';
import { UserEntity } from '../auth/entities/user.entity';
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
    private readonly bankRuleRepo: Repository<BankRuleEntity>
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

  async upsertPayoutAccount(userId: string, dto: UpsertPayoutAccountDto): Promise<PayoutAccount> {
    if (!(await this.configuredBankCodes()).has(dto.bankCode)) {
      throw new BusinessException(
        'BANK_NOT_CONFIGURED',
        'Ngân hàng này chưa được cấu hình đọc thông báo, hãy chọn ngân hàng khác',
        HttpStatus.BAD_REQUEST
      );
    }
    const user = await this.findUserOrThrow(userId);
    user.bankCode = dto.bankCode;
    user.bankAccountNo = dto.accountNumber;
    user.bankAccountName = dto.accountName;

    await this.userRepo.save(user);
    return this.toPayoutAccount(user);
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
