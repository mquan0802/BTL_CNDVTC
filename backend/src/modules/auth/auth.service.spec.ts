/* eslint-disable @typescript-eslint/no-unsafe-assignment, @typescript-eslint/no-unsafe-argument */
import { Logger, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import * as bcrypt from 'bcrypt';
import { IsNull, Not, Repository } from 'typeorm';
import { AuthService } from './auth.service';
import { RefreshTokenEntity } from './entities/refresh-token.entity';
import { UserEntity } from './entities/user.entity';
import { RefreshJwtPayload } from './strategies/jwt-refresh.strategy';

// Mock toàn bộ google-auth-library ở module level để tránh TypeScript overload error
const mockVerifyIdToken = jest.fn();
jest.mock('google-auth-library', () => ({
  OAuth2Client: jest.fn().mockImplementation(() => ({
    verifyIdToken: mockVerifyIdToken
  }))
}));

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

// ─── Helpers ────────────────────────────────────────────────────────────────

function makeUser(overrides: Partial<UserEntity> = {}): UserEntity {
  return Object.assign(new UserEntity(), {
    id: 'user-uuid-1',
    email: 'test@example.com',
    googleId: 'google-sub-1',
    passwordHash: null,
    username: 'Test User',
    avatarUrl: 'https://example.com/avatar.png',
    status: 'ACTIVE' as const,
    bankCode: null,
    bankAccountNo: null,
    bankAccountName: null,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...overrides
  });
}

function makeRefreshToken(overrides: Partial<RefreshTokenEntity> = {}): RefreshTokenEntity {
  const expiresAt = new Date();
  expiresAt.setDate(expiresAt.getDate() + 7);
  return Object.assign(new RefreshTokenEntity(), {
    id: 'token-uuid-1',
    userId: 'user-uuid-1',
    tokenHash: 'some-hash',
    expiresAt,
    revokedAt: null,
    createdAt: new Date(),
    ...overrides
  });
}

// ─── Mocks ──────────────────────────────────────────────────────────────────

const mockUserRepo = () => ({
  findOne: jest.fn(),
  save: jest.fn(),
  create: jest.fn(),
  update: jest.fn(),
  manager: { query: jest.fn() }
});

const mockRefreshTokenRepo = () => ({
  findOne: jest.fn(),
  save: jest.fn(),
  create: jest.fn(),
  update: jest.fn(),
  delete: jest.fn()
});

const mockJwtService = () => ({
  sign: jest.fn().mockReturnValue('signed-jwt-token'),
  decode: jest.fn()
});

// ─── Test Suite ─────────────────────────────────────────────────────────────

describe('AuthService', () => {
  let service: AuthService;
  let userRepo: jest.Mocked<Repository<UserEntity>>;
  let refreshTokenRepo: jest.Mocked<Repository<RefreshTokenEntity>>;
  let jwtService: jest.Mocked<JwtService>;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        AuthService,
        { provide: getRepositoryToken(UserEntity), useFactory: mockUserRepo },
        { provide: getRepositoryToken(RefreshTokenEntity), useFactory: mockRefreshTokenRepo },
        { provide: JwtService, useFactory: mockJwtService }
      ]
    }).compile();

    service = module.get(AuthService);
    userRepo = module.get(getRepositoryToken(UserEntity));
    refreshTokenRepo = module.get(getRepositoryToken(RefreshTokenEntity));
    jwtService = module.get(JwtService);

    // Setup mock verifyIdToken mặc định trả token hợp lệ
    mockVerifyIdToken.mockResolvedValue({
      getPayload: () => ({
        sub: 'google-sub-1',
        email: 'test@example.com',
        name: 'Test User',
        picture: 'https://example.com/avatar.png'
      })
    });
  });

  afterEach(() => jest.clearAllMocks());

  // ── googleSignIn ───────────────────────────────────────────────────────────

  describe('googleSignIn', () => {
    it('tạo user mới khi chưa có tài khoản', async () => {
      const newUser = makeUser();
      userRepo.findOne.mockResolvedValueOnce(null); // chưa có googleId
      userRepo.findOne.mockResolvedValueOnce(null); // chưa có email
      userRepo.create.mockReturnValue(newUser);
      userRepo.save.mockResolvedValue(newUser);
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      const result = await service.googleSignIn('valid-id-token');

      expect(userRepo.save).toHaveBeenCalledTimes(1);
      expect(result).toHaveProperty('accessToken');
      expect(result).toHaveProperty('refreshToken');
      expect(result.user.email).toBe('test@example.com');
    });

    it('user đã có tài khoản nhưng chưa có ảnh → lấy ảnh Google', async () => {
      const existingUser = makeUser({ avatarUrl: null });
      const updatedUser = makeUser({ avatarUrl: 'https://example.com/avatar.png' });
      userRepo.findOne.mockResolvedValueOnce(existingUser);
      userRepo.save.mockResolvedValue(updatedUser);
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      const result = await service.googleSignIn('valid-id-token');

      // userRepo.save phải được gọi để cập nhật avatar
      expect(userRepo.save).toHaveBeenCalledTimes(1);
      expect(userRepo.save).toHaveBeenCalledWith(
        expect.objectContaining({ avatarUrl: 'https://example.com/avatar.png' })
      );
      // refreshTokenRepo.save được gọi riêng để lưu refresh token
      expect(refreshTokenRepo.save).toHaveBeenCalledTimes(1);
      expect(result.user.avatarUrl).toBe('https://example.com/avatar.png');
    });

    it('không đè ảnh người dùng tự chọn bằng ảnh Google (cả khi gộp tài khoản theo email)', async () => {
      userRepo.findOne.mockResolvedValueOnce(makeUser({ avatarUrl: 'https://cloudinary/mine.png' }));
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      const result = await service.googleSignIn('valid-id-token');
      expect(userRepo.save).not.toHaveBeenCalled();
      expect(result.user.avatarUrl).toBe('https://cloudinary/mine.png');

      userRepo.findOne.mockResolvedValueOnce(null);
      userRepo.findOne.mockResolvedValueOnce(makeUser({ googleId: null, avatarUrl: 'https://cloudinary/mine.png' }));
      userRepo.save.mockImplementation((u) => Promise.resolve(u as UserEntity));
      await service.googleSignIn('valid-id-token');
      expect(userRepo.save).toHaveBeenCalledWith(expect.objectContaining({ avatarUrl: 'https://cloudinary/mine.png' }));
    });

    it('từ chối Google token có email chưa xác minh', async () => {
      mockVerifyIdToken.mockResolvedValueOnce({
        getPayload: () => ({ sub: 'google-sub-2', email: 'test@example.com', email_verified: false })
      });

      await expect(service.googleSignIn('valid-id-token')).rejects.toThrow(
        new UnauthorizedException('Email tài khoản Google chưa được xác minh')
      );
      expect(userRepo.findOne).not.toHaveBeenCalled();
    });

    it('không gọi save user khi avatar không thay đổi', async () => {
      const existingUser = makeUser({ avatarUrl: 'https://example.com/avatar.png' });
      userRepo.findOne.mockResolvedValueOnce(existingUser);
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      await service.googleSignIn('valid-id-token');

      // userRepo.save không được gọi (avatar không đổi)
      expect(userRepo.save).not.toHaveBeenCalled();
      // refresh token vẫn được lưu
      expect(refreshTokenRepo.save).toHaveBeenCalledTimes(1);
    });

    it('ném UnauthorizedException khi Google token không hợp lệ', async () => {
      mockVerifyIdToken.mockRejectedValueOnce(new Error('invalid'));

      await expect(service.googleSignIn('bad-token')).rejects.toThrow(UnauthorizedException);
    });

    it('ghi lý do Google từ chối ở mức warn nhưng không ghi token/payload', async () => {
      const warn = jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
      mockVerifyIdToken.mockRejectedValueOnce(new Error('Invalid token signature: eyJhbGciOi.secret.sig'));

      await expect(service.googleSignIn('eyJhbGciOi.secret.sig')).rejects.toThrow(UnauthorizedException);

      expect(warn).toHaveBeenCalledWith('Google ID Token bị từ chối: Invalid token signature');
      warn.mockRestore();
    });

    it('ném UnauthorizedException khi tài khoản bị khóa', async () => {
      userRepo.findOne.mockResolvedValueOnce(makeUser({ status: 'LOCKED' }));

      await expect(service.googleSignIn('valid-id-token')).rejects.toThrow(
        new UnauthorizedException('Tài khoản đã bị khóa')
      );
    });

    it('liên kết googleId vào tài khoản email đã có', async () => {
      const existingByEmail = makeUser({ googleId: null });
      userRepo.findOne.mockResolvedValueOnce(null); // chưa có googleId
      userRepo.findOne.mockResolvedValueOnce(existingByEmail); // có email
      userRepo.save.mockResolvedValue({ ...existingByEmail, googleId: 'google-sub-1' });
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      await service.googleSignIn('valid-id-token');

      expect(userRepo.save).toHaveBeenCalledWith(expect.objectContaining({ googleId: 'google-sub-1' }));
    });
  });

  // ── demoSignIn ─────────────────────────────────────────────────────────────

  describe('demoSignIn', () => {
    const PASSWORD = 'secret123';
    let hash: string;

    beforeAll(async () => {
      hash = await bcrypt.hash(PASSWORD, 10);
    });

    it('trả token khi email và mật khẩu đúng', async () => {
      const user = makeUser({ passwordHash: hash });
      userRepo.findOne.mockResolvedValue(user);
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
      refreshTokenRepo.save.mockResolvedValue(makeRefreshToken());

      const result = await service.demoSignIn('test@example.com', PASSWORD);

      expect(result).toHaveProperty('accessToken');
    });

    it('ném UnauthorizedException khi mật khẩu sai', async () => {
      const user = makeUser({ passwordHash: hash });
      userRepo.findOne.mockResolvedValue(user);

      await expect(service.demoSignIn('test@example.com', 'wrong')).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi user không có password_hash (Google user)', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ passwordHash: null }));

      await expect(service.demoSignIn('test@example.com', PASSWORD)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi email không tồn tại', async () => {
      userRepo.findOne.mockResolvedValue(null);

      await expect(service.demoSignIn('nobody@example.com', PASSWORD)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi tài khoản bị khóa', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ passwordHash: hash, status: 'LOCKED' }));

      await expect(service.demoSignIn('test@example.com', PASSWORD)).rejects.toThrow(
        new UnauthorizedException('Tài khoản đã bị khóa')
      );
    });
  });

  // ── refresh ────────────────────────────────────────────────────────────────

  describe('refresh', () => {
    const payload: RefreshJwtPayload = { sub: 'user-uuid-1', tokenId: 'some-id' };

    it('xoay vòng: thu hồi token cũ, cấp token mới', async () => {
      const user = makeUser();
      const storedToken = makeRefreshToken({ user, revokedAt: null });
      userRepo.findOne.mockResolvedValue(user);
      refreshTokenRepo.findOne.mockResolvedValue(storedToken);
      refreshTokenRepo.save.mockResolvedValue({ ...storedToken, revokedAt: new Date() });
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());

      const result = await service.refresh('raw-refresh-token', payload);

      // Token cũ phải bị thu hồi
      expect(refreshTokenRepo.save).toHaveBeenCalledWith(expect.objectContaining({ revokedAt: expect.any(Date) }));
      expect(userRepo.findOne).toHaveBeenCalledWith({
        where: { id: payload.sub },
        lock: { mode: 'pessimistic_write' }
      });
      expect(refreshTokenRepo.findOne).toHaveBeenCalledWith({
        where: { tokenHash: expect.any(String) },
        lock: { mode: 'pessimistic_write' }
      });
      expect(result).toHaveProperty('accessToken');
      expect(result).toHaveProperty('refreshToken');
    });

    it('ném UnauthorizedException khi token đã bị xoay quá 60 giây (QT-14)', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken({ revokedAt: new Date(Date.now() - 61_000) }));

      await expect(service.refresh('revoked-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('token vừa bị xoay trong 60 giây vẫn đổi được (phản hồi lần trước bị mất), không kéo dài mốc thu hồi', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken({ revokedAt: new Date(Date.now() - 30_000) }));
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());

      const result = await service.refresh('just-rotated-token', payload);

      expect(result).toHaveProperty('refreshToken');
      // save duy nhất là lưu token MỚI, không đụng revokedAt của token cũ
      expect(refreshTokenRepo.save).toHaveBeenCalledTimes(1);
      expect(refreshTokenRepo.save).toHaveBeenCalledWith(expect.objectContaining({ revokedAt: null }));
    });

    it('ném UnauthorizedException khi token không tìm thấy trong DB', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      refreshTokenRepo.findOne.mockResolvedValue(null);

      await expect(service.refresh('unknown-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi token đã hết hạn trong DB', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      const past = new Date(Date.now() - 1000);
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken({ expiresAt: past, revokedAt: null }));

      await expect(service.refresh('expired-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi stored userId không khớp với payload.sub', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      const storedToken = makeRefreshToken({ userId: 'other-user-uuid' });
      refreshTokenRepo.findOne.mockResolvedValue(storedToken);

      await expect(service.refresh('mismatched-user-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('không tìm token hoặc cấp token mới cho tài khoản đã khóa', async () => {
      userRepo.findOne.mockResolvedValue(makeUser({ status: 'LOCKED' }));

      await expect(service.refresh('raw-refresh-token', payload)).rejects.toThrow(
        new UnauthorizedException('Tài khoản đã bị khóa')
      );
      expect(refreshTokenRepo.findOne).not.toHaveBeenCalled();
      expect(refreshTokenRepo.save).not.toHaveBeenCalled();
    });
  });

  describe('setAccountStatus', () => {
    it('khóa tài khoản: XOÁ mọi refresh token (không để ân hạn cứu) và mọi device token (hết nhận push)', async () => {
      const user = makeUser();
      userRepo.findOne.mockResolvedValue(user);
      userRepo.save.mockResolvedValue({ ...user, status: 'LOCKED' });
      refreshTokenRepo.delete.mockResolvedValue({ affected: 2 } as any);

      await service.setAccountStatus(user.id, 'LOCKED');

      expect(userRepo.findOne).toHaveBeenCalledWith({
        where: { id: user.id },
        lock: { mode: 'pessimistic_write' }
      });
      expect(userRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'LOCKED' }));
      expect(refreshTokenRepo.delete).toHaveBeenCalledWith({ userId: user.id });
      expect(refreshTokenRepo.update).not.toHaveBeenCalled();
      expect((userRepo as unknown as { manager: { query: jest.Mock } }).manager.query).toHaveBeenCalledWith(
        'DELETE FROM device_tokens WHERE user_id = $1',
        [user.id]
      );
    });

    it('mở khóa không phục hồi refresh token đã bị xoá', async () => {
      const user = makeUser();
      userRepo.findOne.mockResolvedValueOnce(user).mockResolvedValueOnce({ ...user, status: 'LOCKED' });
      userRepo.save.mockResolvedValue(user);

      await service.setAccountStatus(user.id, 'LOCKED');
      await service.setAccountStatus(user.id, 'ACTIVE');

      userRepo.findOne.mockResolvedValue(user);
      refreshTokenRepo.findOne.mockResolvedValue(null);

      await expect(service.refresh('old-refresh-token', { sub: user.id, tokenId: 'old-token-id' })).rejects.toThrow(
        UnauthorizedException
      );
      expect(refreshTokenRepo.delete).toHaveBeenCalledTimes(1);
      expect(refreshTokenRepo.save).not.toHaveBeenCalled();
    });
  });

  it('cấp access token 15 phút và refresh token 7 ngày', async () => {
    const user = makeUser();
    userRepo.findOne.mockResolvedValue(user);
    refreshTokenRepo.create.mockReturnValue(makeRefreshToken());
    refreshTokenRepo.save.mockImplementation((token) => Promise.resolve(token as RefreshTokenEntity));
    const now = Date.now();

    await service.googleSignIn('valid-id-token');

    expect(jwtService.sign).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({ sub: user.id }),
      expect.objectContaining({ expiresIn: '15m' })
    );
    expect(jwtService.sign).toHaveBeenNthCalledWith(
      2,
      expect.objectContaining({ sub: user.id }),
      expect.objectContaining({ expiresIn: 7 * 24 * 60 * 60 })
    );
    const savedRefreshToken = refreshTokenRepo.create.mock.calls[0]?.[0] as Partial<RefreshTokenEntity>;
    expect(savedRefreshToken.expiresAt?.getTime()).toBeGreaterThanOrEqual(now + 7 * 24 * 60 * 60 * 1000 - 1000);
    expect(savedRefreshToken.expiresAt?.getTime()).toBeLessThanOrEqual(Date.now() + 7 * 24 * 60 * 60 * 1000 + 1000);
  });

  // ── signOut ────────────────────────────────────────────────────────────────

  describe('signOut', () => {
    it('xoá token tương ứng và các token đã bị xoay của user (không còn đổi được trong ân hạn)', async () => {
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken());
      userRepo.findOne.mockResolvedValue(makeUser());
      refreshTokenRepo.delete.mockResolvedValue({ affected: 1 } as any);

      await service.signOut('some-refresh-token');

      expect(userRepo.findOne).toHaveBeenCalledWith({
        where: { id: 'user-uuid-1' },
        lock: { mode: 'pessimistic_write' }
      });
      expect(refreshTokenRepo.delete).toHaveBeenCalledWith({ tokenHash: expect.any(String) });
      expect(refreshTokenRepo.delete).toHaveBeenCalledWith({ userId: 'user-uuid-1', revokedAt: Not(IsNull()) });
      expect(refreshTokenRepo.update).not.toHaveBeenCalled();
    });

    it('token không tồn tại thì không truy vấn cập nhật DB', async () => {
      refreshTokenRepo.findOne.mockResolvedValue(null);

      await service.signOut('unknown-token');

      expect(refreshTokenRepo.delete).not.toHaveBeenCalled();
    });
  });

  // ── signOutAll ─────────────────────────────────────────────────────────────

  describe('signOutAll', () => {
    it('thu hồi toàn bộ token của user', async () => {
      userRepo.findOne.mockResolvedValue(makeUser());
      refreshTokenRepo.delete.mockResolvedValue({ affected: 3 } as any);

      await service.signOutAll('user-uuid-1');

      expect(refreshTokenRepo.delete).toHaveBeenCalledWith({ userId: 'user-uuid-1' });
      expect(userRepo.findOne).toHaveBeenCalledWith({
        where: { id: 'user-uuid-1' },
        lock: { mode: 'pessimistic_write' }
      });
    });
  });
});
