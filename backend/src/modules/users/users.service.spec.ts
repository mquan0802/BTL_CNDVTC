import { ArgumentMetadata, ExecutionContext, Logger, ValidationPipe } from '@nestjs/common';
import { from, lastValueFrom } from 'rxjs';
import { Repository } from 'typeorm';
import { LoggingInterceptor } from 'src/common/interceptors/logging.interceptor';
import { UserEntity } from '../auth/entities/user.entity';
import { BankRuleEntity } from '../payments/entities/bank-rule.entity';
import { VIETQR_BANKS } from './constants/vietqr-banks.constant';
import { UpdateProfileDto } from './dto/update-profile.dto';
import type { PayoutAccount } from './interfaces';
import { UsersService } from './users.service';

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
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

describe('UsersService', () => {
  let service: UsersService;
  let userRepo: jest.Mocked<Repository<UserEntity>>;
  let bankRuleRepo: jest.Mocked<Repository<BankRuleEntity>>;

  beforeEach(() => {
    userRepo = {
      find: jest.fn(),
      findOne: jest.fn(),
      save: jest.fn()
    } as unknown as jest.Mocked<Repository<UserEntity>>;
    // Mặc định đã cấu hình VCB và MB; ca nào cần khác thì mock lại.
    bankRuleRepo = {
      find: jest.fn().mockResolvedValue([{ bankCode: 'VCB' }, { bankCode: 'MB' }])
    } as unknown as jest.Mocked<Repository<BankRuleEntity>>;
    service = new UsersService(userRepo, bankRuleRepo);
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
});
