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
      save: jest.fn()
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
    const existing = { id: 'intent-1', settlementId: SETTLEMENT_ID, refCode: 'BTL000000' } as PaymentIntentEntity;
    repo.findOne.mockResolvedValue(existing);

    const result = await service.createOrGet(SETTLEMENT_ID, A.userId);

    expect(result).toBe(existing);
    expect(repo.save).not.toHaveBeenCalled();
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
