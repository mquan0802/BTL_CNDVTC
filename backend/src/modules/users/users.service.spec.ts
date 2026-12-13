import { ArgumentMetadata, ExecutionContext, Logger, ValidationPipe } from '@nestjs/common';
import { from, lastValueFrom } from 'rxjs';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { LoggingInterceptor } from 'src/common/interceptors/logging.interceptor';
import { UserEntity } from '../auth/entities/user.entity';
import type { IdentityService } from '../identity/identity.service';
import type { NotificationsService } from '../notifications/notifications.service';
import { BankRuleEntity } from '../payments/entities/bank-rule.entity';
import { VIETQR_BANKS } from './constants/vietqr-banks.constant';
import { UpdateProfileDto } from './dto/update-profile.dto';
import type { PayoutAccount } from './interfaces';
import { UsersService } from './users.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

jest.mock('../admin/is-admin-email', () => ({
  isAdminEmail: (email: string | null | undefined) => email === 'private@example.com'
}));

function makeUser(overrides: Partial<UserEntity> = {}): UserEntity {
  return Object.assign(new UserEntity(), {
    id: 'user-1',
    email: 'private@example.com',
    googleId: 'google-1',
    passwordHash: null,
    username: 'Private User',
    avatarUrl: 'https://example.com/avatar.png',
    status: 'ACTIVE' as const,
    bankCode: 'VCB',
    bankAccountNo: '0123456789',
    bankAccountName: 'PRIVATE USER',
    kycStatus: 'VERIFIED' as const,
    legalName: 'Private User',
    kycVerifiedAt: new Date(),
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

describe('UsersService', () => {
  let service: UsersService;
  let userRepo: jest.Mocked<Repository<UserEntity>>;
  let bankRuleRepo: jest.Mocked<Repository<BankRuleEntity>>;
  let identityService: { assertStepUp: jest.Mock; kycRequired: jest.Mock };
  let notificationsService: { notifyAfterCommit: jest.Mock };

  beforeEach(() => {
    userRepo = {
      find: jest.fn(),
      findOne: jest.fn(),
      save: jest.fn(),
      query: jest.fn()
    } as unknown as jest.Mocked<Repository<UserEntity>>;
    // Mặc định đã cấu hình VCB và MB; ca nào cần khác thì mock lại.
    bankRuleRepo = {
      find: jest.fn().mockResolvedValue([{ bankCode: 'VCB' }, { bankCode: 'MB' }])
    } as unknown as jest.Mocked<Repository<BankRuleEntity>>;
    identityService = {
      assertStepUp: jest.fn().mockResolvedValue(undefined),
      kycRequired: jest.fn(() => new BusinessException('KYC_REQUIRED', 'Cần eKYC', 403))
    };
    notificationsService = { notifyAfterCommit: jest.fn() };
    service = new UsersService(
      userRepo,
      bankRuleRepo,
      identityService as unknown as IdentityService,
      notificationsService as unknown as NotificationsService
    );
  });

  afterEach(() => jest.restoreAllMocks());

  it('returns only name and avatar in another user public profile', async () => {
    userRepo.findOne.mockResolvedValue(makeUser());

    const result = await service.getPublicProfile('user-1');

    expect(result).toEqual({
      id: 'user-1',
      displayName: 'Private User',
      avatarUrl: 'https://example.com/avatar.png'
    });
    expect(result).not.toHaveProperty('email');
    expect(result).not.toHaveProperty('accountNumber');
    expect(result).not.toHaveProperty('bankAccountNo');
  });

  it('does not allow PATCH profile data to change id or email', async () => {
    const user = makeUser();
    userRepo.findOne.mockResolvedValue(user);
    userRepo.save.mockResolvedValue(user);

    await service.updateOwnProfile('user-1', {
      displayName: 'New Name',
      id: 'attacker-id',
      email: 'attacker@example.com'
    } as UpdateProfileDto);

    expect(userRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ id: 'user-1', email: 'private@example.com', username: 'New Name' })
    );

    const pipe = new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true });
    const metadata: ArgumentMetadata = { type: 'body', metatype: UpdateProfileDto };
    await expect(
      pipe.transform({ displayName: 'New Name', email: 'attacker@example.com' }, metadata)
    ).rejects.toThrow();
  });

  it('does not write the account number to logs while saving and reading payout data', async () => {
    const accountNumber = '0123456789';
    const user = makeUser({ bankCode: null, bankAccountNo: null, bankAccountName: null });
    userRepo.findOne.mockResolvedValue(user);
    userRepo.save.mockResolvedValue(user);

    const loggerSpy = jest.spyOn(Logger.prototype, 'log').mockImplementation();
    const interceptor = new LoggingInterceptor();

    const runLoggedRequest = async (method: string, url: string, operation: Promise<unknown>) => {
      const context = {
        getType: () => 'http',
        switchToHttp: () => ({
          getRequest: () => ({
            method,
            path: url,
            originalUrl: url,
            headers: { 'x-request-id': 'request-1' },
            body: { accountNumber }
          }),
          getResponse: () => ({ statusCode: 200 })
        })
      } as unknown as ExecutionContext;

      await lastValueFrom(interceptor.intercept(context, { handle: () => from(operation) }));
    };

    await runLoggedRequest(
      'PUT',
      '/users/me/payout-account',
      service.upsertPayoutAccount('user-1', {
        bankCode: 'VCB',
        accountNumber,
        accountName: 'PRIVATE USER'
      })
    );
    await runLoggedRequest('GET', '/users/me/payout-account', service.getPayoutAccount('user-1'));

    const expectedPayoutAccount: PayoutAccount = {
      bankCode: 'VCB',
      accountNumber,
      accountName: 'PRIVATE USER'
    };
    expect(await service.getPayoutAccount('user-1')).toEqual(expectedPayoutAccount);
    expect(loggerSpy.mock.calls.flat().join(' ')).not.toContain(accountNumber);
  });

  it('hồ sơ của chính mình có cờ isAdmin theo danh sách admin', async () => {
    userRepo.findOne.mockResolvedValueOnce(makeUser());
    expect((await service.getOwnProfile('user-1')).isAdmin).toBe(true);

    userRepo.findOne.mockResolvedValueOnce(makeUser({ email: 'someone@example.com' }));
    expect((await service.getOwnProfile('user-1')).isAdmin).toBe(false);
  });

  it('hồ sơ công khai của người khác không lộ cờ isAdmin', async () => {
    userRepo.findOne.mockResolvedValue(makeUser());

    expect(await service.getPublicProfile('user-1')).not.toHaveProperty('isAdmin');
  });

  it('danh sách VietQR có MB, VCB, VPB kèm đúng mã BIN', () => {
    expect(VIETQR_BANKS).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ code: 'MB', bin: '970422' }),
        expect.objectContaining({ code: 'VCB', bin: '970436' }),
        expect.objectContaining({ code: 'VPB', bin: '970432' })
      ])
    );
  });

  it('bộ chọn ngân hàng chỉ có ngân hàng gắn với quy tắc thông báo đang bật, bỏ dòng chưa gắn ngân hàng', async () => {
    bankRuleRepo.find.mockResolvedValue([
      { bankCode: 'MB' },
      { bankCode: null },
      { bankCode: 'MB' }
    ] as BankRuleEntity[]);

    expect(await service.getBanks()).toEqual([{ code: 'MB', bin: '970422', name: 'MBBank' }]);
    expect(bankRuleRepo.find).toHaveBeenCalledWith(expect.objectContaining({ where: { enabled: true } }));
  });

  it('từ chối lưu tài khoản nhận tiền ở ngân hàng chưa cấu hình thông báo, không ghi gì', async () => {
    bankRuleRepo.find.mockResolvedValue([{ bankCode: 'MB' }] as BankRuleEntity[]);

    await expect(
      service.upsertPayoutAccount('user-1', { bankCode: 'VCB', accountNumber: '0123', accountName: 'A' })
    ).rejects.toMatchObject({ errorCode: 'BANK_NOT_CONFIGURED', status: 400 });
    expect(userRepo.save).not.toHaveBeenCalled();
  });

  // Dữ liệu sinh từ api.vietqr.io; các bất biến dưới đây chặn lỗi gõ tay nếu
  // sau này có người sửa thẳng vào file hằng số thay vì chạy lại lệnh đối chiếu.
  it('mọi mã BIN đúng 6 chữ số, và không có BIN hay code nào trùng nhau', () => {
    const banks = VIETQR_BANKS;

    expect(banks.filter((b) => !/^\d{6}$/.test(b.bin))).toEqual([]);
    expect(new Set(banks.map((b) => b.bin)).size).toBe(banks.length);
    expect(new Set(banks.map((b) => b.code)).size).toBe(banks.length);
    expect(banks.filter((b) => b.name.trim() === '')).toEqual([]);
  });

  describe('eKYC EK-02: đổi tài khoản nhận tiền', () => {
    const MINUTE = 60_000;
    const newAccount = { bankCode: 'MB', accountNumber: '9999888877', accountName: 'Private User' };

    beforeEach(() => userRepo.save.mockImplementation((u) => Promise.resolve(u as UserEntity)));

    it('chưa xác minh danh tính thì không khai báo được, không ghi gì', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ kycStatus: 'UNVERIFIED', legalName: null, kycVerifiedAt: null }));

      await expect(service.upsertPayoutAccount('user-1', newAccount)).rejects.toMatchObject({
        errorCode: 'KYC_REQUIRED'
      });
      expect(userRepo.save).not.toHaveBeenCalled();
    });

    it('tên chủ tài khoản khác họ tên trên CCCD thì từ chối', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());

      await expect(
        service.upsertPayoutAccount('user-1', { ...newAccount, accountName: 'Someone Else' })
      ).rejects.toMatchObject({ errorCode: 'ACCOUNT_NAME_MISMATCH', status: 400 });
      expect(userRepo.save).not.toHaveBeenCalled();
    });

    it('tên có dấu, chữ thường, thừa khoảng trắng vẫn khớp và được lưu dạng viết hoa không dấu', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ legalName: 'Nguyễn Văn Đạt', bankAccountName: 'NGUYEN VAN DAT' }));

      const result = await service.upsertPayoutAccount('user-1', {
        bankCode: 'VCB',
        accountNumber: '0123456789',
        accountName: '  nguyen  van   dat '
      });
      expect(result.accountName).toBe('NGUYEN VAN DAT');
    });

    it('đổi sang số khác: bắt quét mặt, token sai thì không ghi gì', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      identityService.assertStepUp.mockRejectedValue(new BusinessException('STEP_UP_REQUIRED', 'Cần quét mặt', 403));

      await expect(service.upsertPayoutAccount('user-1', newAccount)).rejects.toMatchObject({
        errorCode: 'STEP_UP_REQUIRED'
      });
      expect(identityService.assertStepUp).toHaveBeenCalledWith(expect.anything(), 'PAYOUT_CHANGE', undefined);
      expect(userRepo.save).not.toHaveBeenCalled();
    });

    it('đổi xong: thu hồi QR đang trỏ vào số cũ và gửi cảnh báo không lộ đủ số tài khoản', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());

      await service.upsertPayoutAccount('user-1', newAccount, 'token');

      expect(identityService.assertStepUp).toHaveBeenCalledWith(expect.anything(), 'PAYOUT_CHANGE', 'token');
      expect(userRepo.query).toHaveBeenCalledWith(expect.stringContaining('UPDATE payment_intents'), ['user-1']);
      const [[build]] = notificationsService.notifyAfterCommit.mock.calls as [[() => Promise<{ body: string }[]>]];
      const [alert] = await build();
      expect(alert.body).toContain('MB ****8877');
      expect(alert.body).not.toContain('9999888877');
    });

    it('giữ nguyên số, chỉ gõ lại tên: không cần quét mặt, không thu hồi QR', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ kycVerifiedAt: new Date(Date.now() - 60 * MINUTE) }));

      await service.upsertPayoutAccount('user-1', {
        bankCode: 'VCB',
        accountNumber: '0123456789',
        accountName: 'PRIVATE USER'
      });

      expect(identityService.assertStepUp).not.toHaveBeenCalled();
      expect(userRepo.query).not.toHaveBeenCalled();
      expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
    });

    it('khai báo lần đầu trong 15 phút sau eKYC thì không cần quét lại; quá 15 phút thì phải quét', async () => {
      const noAccount = { bankCode: null, bankAccountNo: null, bankAccountName: null };
      userRepo.findOne.mockResolvedValueOnce(
        makeUser({ ...noAccount, kycVerifiedAt: new Date(Date.now() - 10 * MINUTE) })
      );
      await service.upsertPayoutAccount('user-1', newAccount);
      expect(identityService.assertStepUp).not.toHaveBeenCalled();
      expect(userRepo.query).not.toHaveBeenCalled();

      userRepo.findOne.mockResolvedValueOnce(
        makeUser({ ...noAccount, kycVerifiedAt: new Date(Date.now() - 20 * MINUTE) })
      );
      await service.upsertPayoutAccount('user-1', newAccount, 'token');
      expect(identityService.assertStepUp).toHaveBeenCalledTimes(1);
    });
  });
});
