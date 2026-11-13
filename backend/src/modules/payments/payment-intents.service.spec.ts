import { NotFoundException } from '@nestjs/common';
import { QueryFailedError, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { PayoutAccount } from 'src/modules/users/interfaces';
import { UsersService } from 'src/modules/users/users.service';
import { PaymentErrorCode } from './constants/payment-error-code.constant';
import { PaymentIntentEntity } from './entities/payment-intent.entity';
import { PaymentIntentsService } from './payment-intents.service';
import { buildVietQrPayload } from './vietqr';

const GROUP_ID = 'group-1';
const SETTLEMENT_ID = 'settlement-1';
// A nợ nhóm (người trả), B là chủ nợ (người nhận).
const A = { userId: 'user-a', memberId: 'member-a' };
const B = { userId: 'user-b', memberId: 'member-b' };

const memberOf = (m: { userId: string; memberId: string }): GroupMemberEntity =>
  ({ id: m.memberId, userId: m.userId, groupId: GROUP_ID, role: 'MEMBER', leftAt: null }) as GroupMemberEntity;

function makeSettlement(over: Partial<SettlementEntity> = {}): SettlementEntity {
  return Object.assign(new SettlementEntity(), {
    id: SETTLEMENT_ID,
    groupId: GROUP_ID,
    payerMemberId: A.memberId,
    payeeMemberId: B.memberId,
    amount: '100000',
    paymentMethod: 'MANUAL',
    status: 'PENDING',
    createdByMemberId: B.memberId,
    confirmedAt: null,
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    ...over
  });
}

const PAYOUT: PayoutAccount = { bankCode: 'MB', accountNumber: '0123456789', accountName: 'NGUYEN VAN B' };
const MB_BIN = '970422';

/** Chuỗi QR của mã đã tạo trước đó cho PAYOUT — để nhánh idempotent nhận ra 'vẫn đúng số tài khoản'. */
const payloadFor = (account: PayoutAccount, refCode: string) =>
  buildVietQrPayload({
    bankBin: MB_BIN,
    accountNumber: account.accountNumber,
    accountName: account.accountName,
    amount: '100000',
    referenceCode: refCode
  });

async function expectBusinessException(promise: Promise<unknown>): Promise<BusinessException> {
  try {
    await promise;
    throw new Error('Expected a BusinessException');
  } catch (error) {
    if (error instanceof BusinessException) {
      return error;
    }
    throw error;
  }
}

describe('PaymentIntentsService', () => {
  let service: PaymentIntentsService;
  let repo: jest.Mocked<Repository<PaymentIntentEntity>>;
  let settlementsService: jest.Mocked<SettlementsService>;
  let groupsService: jest.Mocked<GroupsService>;
  let usersService: jest.Mocked<UsersService>;

  beforeEach(() => {
    repo = {
      findOne: jest.fn(),
      create: jest.fn((v: Partial<PaymentIntentEntity>) => Object.assign(new PaymentIntentEntity(), v)),
      save: jest.fn(),
      update: jest.fn()
    } as unknown as jest.Mocked<Repository<PaymentIntentEntity>>;
    settlementsService = {
      get: jest.fn(),
      markAsGatewayPayment: jest.fn()
    } as unknown as jest.Mocked<SettlementsService>;
    groupsService = { getActiveMembers: jest.fn() } as unknown as jest.Mocked<GroupsService>;
    usersService = { getPayoutAccount: jest.fn() } as unknown as jest.Mocked<UsersService>;

    repo.findOne.mockResolvedValue(null);
    settlementsService.get.mockResolvedValue(makeSettlement());
    groupsService.getActiveMembers.mockResolvedValue([memberOf(A), memberOf(B)]);
    usersService.getPayoutAccount.mockResolvedValue(PAYOUT);
    repo.save.mockImplementation((v) => Promise.resolve({ id: 'intent-1', ...v }) as Promise<PaymentIntentEntity>);

    service = new PaymentIntentsService(repo, settlementsService, groupsService, usersService);
  });

  it('người trả tạo được mã QR — BIN và số tài khoản lấy đúng từ tài khoản nhận tiền của người nhận', async () => {
    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(result.qrPayload).toContain('970422'); // BIN của MB theo VIETQR_BANKS
    expect(result.qrPayload).toContain(PAYOUT.accountNumber);
    expect(result.refCode).toMatch(/^BTL/);
    expect(settlementsService.markAsGatewayPayment).toHaveBeenCalledWith(SETTLEMENT_ID);
  });

  it('gọi lại lần hai trả về đúng intent đã tạo, không sinh refCode mới', async () => {
    const existing = {
      id: 'intent-1',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      qrPayload: payloadFor(PAYOUT, 'BTL000000'),
      expiresAt: new Date(Date.now() + 60_000),
      revokedAt: null
    } as PaymentIntentEntity;
    repo.findOne.mockResolvedValue(existing);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(result).toBe(existing);
    expect(repo.save).not.toHaveBeenCalled();
    expect(repo.update).not.toHaveBeenCalled();
  });

  it('người nhận đã đổi số tài khoản: thu hồi mã còn hạn trỏ vào số cũ, sinh mã mới với số mới', async () => {
    const OLD: PayoutAccount = { ...PAYOUT, accountNumber: '1111222233' };
    const live = {
      id: 'intent-live',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      qrPayload: payloadFor(OLD, 'BTL000000'),
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      revokedAt: null
    } as PaymentIntentEntity;
    repo.findOne.mockResolvedValueOnce(live);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(repo.update).toHaveBeenCalledTimes(1);
    expect(repo.update.mock.calls[0]?.[0]).toEqual({ id: 'intent-live' });
    expect(result.qrPayload).toContain(PAYOUT.accountNumber);
    expect(result.qrPayload).not.toContain(OLD.accountNumber);
  });

  it('người nhận đã xóa tài khoản nhận tiền: thu hồi mã cũ và báo PAYEE_PAYOUT_ACCOUNT_MISSING', async () => {
    repo.findOne.mockResolvedValueOnce({
      id: 'intent-live',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      qrPayload: payloadFor(PAYOUT, 'BTL000000'),
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      revokedAt: null
    } as PaymentIntentEntity);
    usersService.getPayoutAccount.mockResolvedValue(null);

    const error = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, A.userId));

    expect(error.errorCode).toBe(PaymentErrorCode.PAYEE_PAYOUT_ACCOUNT_MISSING);
    expect(repo.update.mock.calls[0]?.[0]).toEqual({ id: 'intent-live' });
  });

  it('intent đã hết hạn thì thu hồi và sinh mã mới dù không truyền forceNew', async () => {
    const expired = {
      id: 'intent-old',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      expiresAt: new Date(Date.now() - 1000),
      revokedAt: null
    } as PaymentIntentEntity;
    repo.findOne.mockResolvedValueOnce(expired);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(repo.update).toHaveBeenCalledTimes(1);
    expect(repo.update.mock.calls[0]?.[0]).toEqual({ id: 'intent-old' });
    expect(repo.update.mock.calls[0]?.[1]?.revokedAt).toBeInstanceOf(Date);
    expect(result.refCode).toMatch(/^BTL/);
    expect(result.refCode).not.toBe('BTL000000');
  });

  it('forceNew=true thu hồi mã còn hiệu lực (chưa hết hạn) và sinh mã mới', async () => {
    const live = {
      id: 'intent-live',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      revokedAt: null
    } as PaymentIntentEntity;
    repo.findOne.mockResolvedValueOnce(live);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId, true);

    expect(repo.update).toHaveBeenCalledTimes(1);
    expect(repo.update.mock.calls[0]?.[0]).toEqual({ id: 'intent-live' });
    expect(repo.update.mock.calls[0]?.[1]?.revokedAt).toBeInstanceOf(Date);
    expect(result.refCode).not.toBe('BTL000000');
  });

  it('người KHÔNG phải người trả gửi forceNew: bị từ chối và mã đang sống KHÔNG bị thu hồi', async () => {
    repo.findOne.mockResolvedValueOnce({
      id: 'intent-live',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      revokedAt: null
    } as PaymentIntentEntity);

    const err = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, B.userId, true));

    expect(err.errorCode).toBe(PaymentErrorCode.NOT_PAYER);
    expect(repo.update).not.toHaveBeenCalled();
  });

  it('người ngoài nhóm gửi forceNew: 404 và mã đang sống KHÔNG bị thu hồi', async () => {
    repo.findOne.mockResolvedValueOnce({
      id: 'intent-live',
      settlementId: SETTLEMENT_ID,
      refCode: 'BTL000000',
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      revokedAt: null
    } as PaymentIntentEntity);
    settlementsService.get.mockRejectedValue(new NotFoundException());

    await expect(service.createOrGet(SETTLEMENT_ID, 'nguoi-la', true)).rejects.toBeInstanceOf(NotFoundException);
    expect(repo.update).not.toHaveBeenCalled();
  });

  it('người KHÔNG phải người trả bị từ chối (403, errorCode NOT_PAYER)', async () => {
    const err = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, B.userId));

    expect(err).toBeInstanceOf(BusinessException);
    expect(err.errorCode).toBe(PaymentErrorCode.NOT_PAYER);
    expect(err.getStatus()).toBe(403);
  });

  it('settlement không ở PENDING (đã AWAITING_CONFIRMATION) bị từ chối', async () => {
    settlementsService.get.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

    const err = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, A.userId));

    expect(err).toBeInstanceOf(BusinessException);
    expect(err.errorCode).toBe(PaymentErrorCode.INVALID_SETTLEMENT_STATE);
  });

  it('người nhận chưa thiết lập tài khoản nhận tiền thì báo rõ, không tạo QR sai', async () => {
    usersService.getPayoutAccount.mockResolvedValue(null);

    const err = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, A.userId));

    expect(err).toBeInstanceOf(BusinessException);
    expect(err.errorCode).toBe(PaymentErrorCode.PAYEE_PAYOUT_ACCOUNT_MISSING);
  });

  it('ngân hàng của người nhận không nằm trong VIETQR_BANKS thì báo rõ', async () => {
    usersService.getPayoutAccount.mockResolvedValue({ ...PAYOUT, bankCode: 'KHONG_TON_TAI' });

    const err = await expectBusinessException(service.createOrGet(SETTLEMENT_ID, A.userId));

    expect(err).toBeInstanceOf(BusinessException);
    expect(err.errorCode).toBe(PaymentErrorCode.UNSUPPORTED_BANK);
  });

  it('người ngoài nhóm nhận 404 vì settlementsService.get đã ném trước', async () => {
    settlementsService.get.mockRejectedValue(new NotFoundException());

    await expect(service.createOrGet(SETTLEMENT_ID, 'nguoi-la')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('đụng UNIQUE(settlement_id) do đua nhau tạo cùng lúc — trả về dòng của người thắng, không ném lỗi', async () => {
    const uniqueViolation = Object.assign(new QueryFailedError('insert', [], new Error('duplicate')), {
      driverError: { code: '23505' }
    });
    const winner = { id: 'intent-1', settlementId: SETTLEMENT_ID, refCode: 'BTL111111' } as PaymentIntentEntity;
    repo.save.mockRejectedValueOnce(uniqueViolation);
    repo.findOne.mockResolvedValueOnce(null).mockResolvedValueOnce(winner);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(result).toBe(winner);
  });
});
