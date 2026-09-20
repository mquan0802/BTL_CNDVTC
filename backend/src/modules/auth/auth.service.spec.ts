/* eslint-disable @typescript-eslint/unbound-method, @typescript-eslint/no-unsafe-assignment, @typescript-eslint/no-unsafe-argument */
import { UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import * as bcrypt from 'bcrypt';
import { IsNull, Repository } from 'typeorm';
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
  update: jest.fn()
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

    it('trả token cho user đã có tài khoản, cập nhật avatar nếu đổi', async () => {
      const existingUser = makeUser({ avatarUrl: 'https://old-avatar.com' });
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
      refreshTokenRepo.findOne.mockResolvedValue(storedToken);
      refreshTokenRepo.save.mockResolvedValue({ ...storedToken, revokedAt: new Date() });
      refreshTokenRepo.create.mockReturnValue(makeRefreshToken());

      const result = await service.refresh('raw-refresh-token', payload);

      // Token cũ phải bị thu hồi
      expect(refreshTokenRepo.save).toHaveBeenCalledWith(expect.objectContaining({ revokedAt: expect.any(Date) }));
      expect(result).toHaveProperty('accessToken');
      expect(result).toHaveProperty('refreshToken');
    });

    it('ném UnauthorizedException khi token đã bị thu hồi (QT-14)', async () => {
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken({ revokedAt: new Date() }));

      await expect(service.refresh('revoked-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi token không tìm thấy trong DB', async () => {
      refreshTokenRepo.findOne.mockResolvedValue(null);

      await expect(service.refresh('unknown-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi token đã hết hạn trong DB', async () => {
      const past = new Date(Date.now() - 1000);
      refreshTokenRepo.findOne.mockResolvedValue(makeRefreshToken({ expiresAt: past, revokedAt: null }));

      await expect(service.refresh('expired-token', payload)).rejects.toThrow(UnauthorizedException);
    });

    it('ném UnauthorizedException khi stored userId không khớp với payload.sub', async () => {
      const storedToken = makeRefreshToken({ userId: 'other-user-uuid' });
      refreshTokenRepo.findOne.mockResolvedValue(storedToken);

      await expect(service.refresh('mismatched-user-token', payload)).rejects.toThrow(UnauthorizedException);
    });
  });

  // ── signOut ────────────────────────────────────────────────────────────────

  describe('signOut', () => {
    it('cập nhật revoked_at cho token tương ứng', async () => {
      refreshTokenRepo.update.mockResolvedValue({ affected: 1 } as any);

      await service.signOut('some-refresh-token');

      expect(refreshTokenRepo.update).toHaveBeenCalledWith(
        { tokenHash: expect.any(String), revokedAt: IsNull() },
        { revokedAt: expect.any(Date) }
      );
    });
  });

  // ── signOutAll ─────────────────────────────────────────────────────────────

  describe('signOutAll', () => {
    it('thu hồi toàn bộ token của user', async () => {
      refreshTokenRepo.update.mockResolvedValue({ affected: 3 } as any);

      await service.signOutAll('user-uuid-1');

      expect(refreshTokenRepo.update).toHaveBeenCalledWith(
        { userId: 'user-uuid-1', revokedAt: IsNull() },
        { revokedAt: expect.any(Date) }
      );
    });
  });
});
