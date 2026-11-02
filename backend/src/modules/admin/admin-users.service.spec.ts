import { NotFoundException } from '@nestjs/common';
import { Repository, SelectQueryBuilder } from 'typeorm';
import { AuthService } from '../auth/auth.service';
import { UserEntity } from '../auth/entities/user.entity';
import { encodeIdCursor } from './admin-pagination';
import { AdminUsersService } from './admin-users.service';

jest.mock('../../config/env', () => ({
  env: { admin: { emails: ['admin@example.com'] } }
}));

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

const USER_ID = '11111111-1111-4111-8111-111111111111';

function makeUser(overrides: Partial<UserEntity> = {}): UserEntity {
  return Object.assign(new UserEntity(), {
    id: USER_ID,
    email: 'user@example.com',
    googleId: null,
    passwordHash: null,
    username: 'user',
    avatarUrl: null,
    status: 'ACTIVE' as const,
    bankCode: 'VCB',
    bankAccountNo: '0123456789',
    bankAccountName: 'NGUYEN VAN A',
    createdAt: new Date('2026-10-01T00:00:00Z'),
    updatedAt: new Date('2026-10-01T00:00:00Z'),
    ...overrides
  });
}

function makeQueryBuilder(rows: UserEntity[]) {
  const qb = {
    where: jest.fn(),
    andWhere: jest.fn(),
    orderBy: jest.fn(),
    addOrderBy: jest.fn(),
    take: jest.fn(),
    getMany: jest.fn().mockResolvedValue(rows)
  };
  for (const fn of [qb.where, qb.andWhere, qb.orderBy, qb.addOrderBy, qb.take]) fn.mockReturnValue(qb);
  return qb;
}

describe('AdminUsersService', () => {
  let service: AdminUsersService;
  let repo: jest.Mocked<Repository<UserEntity>>;
  let authService: { signOutAll: jest.Mock };

  beforeEach(() => {
    repo = {
      findOne: jest.fn(),
      save: jest.fn((entity) => Promise.resolve(entity as UserEntity)),
      createQueryBuilder: jest.fn()
    } as unknown as jest.Mocked<Repository<UserEntity>>;
    authService = { signOutAll: jest.fn().mockResolvedValue(undefined) };
    service = new AdminUsersService(repo, authService as unknown as AuthService);
  });

  describe('lockUser', () => {
    it('đổi status sang LOCKED và thu hồi toàn bộ refresh token của người đó (G2-7.3)', async () => {
      repo.findOne.mockResolvedValue(makeUser());

      const result = await service.lockUser(USER_ID);

      expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ id: USER_ID, status: 'LOCKED' }));
      expect(authService.signOutAll).toHaveBeenCalledWith(USER_ID);
      expect(result.status).toBe('LOCKED');
    });

    it('khóa lại tài khoản đã khóa vẫn thu hồi token, không lỗi', async () => {
      repo.findOne.mockResolvedValue(makeUser({ status: 'LOCKED' }));

      await expect(service.lockUser(USER_ID)).resolves.toMatchObject({ status: 'LOCKED' });
      expect(authService.signOutAll).toHaveBeenCalledWith(USER_ID);
    });

    it('không khóa được tài khoản quản trị viên — trả 409, không đụng token', async () => {
      repo.findOne.mockResolvedValue(makeUser({ email: 'Admin@Example.com' }));

      await expect(service.lockUser(USER_ID)).rejects.toMatchObject({ errorCode: 'ADMIN_ACCOUNT_NOT_LOCKABLE' });
      expect(repo.save).not.toHaveBeenCalled();
      expect(authService.signOutAll).not.toHaveBeenCalled();
    });

    it('người dùng không tồn tại → 404', async () => {
      repo.findOne.mockResolvedValue(null);

      await expect(service.lockUser(USER_ID)).rejects.toThrow(NotFoundException);
      expect(authService.signOutAll).not.toHaveBeenCalled();
    });
  });

  describe('unlockUser', () => {
    it('đổi status về ACTIVE, không khôi phục token đã thu hồi', async () => {
      repo.findOne.mockResolvedValue(makeUser({ status: 'LOCKED' }));

      const result = await service.unlockUser(USER_ID);

      expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ACTIVE' }));
      expect(authService.signOutAll).not.toHaveBeenCalled();
      expect(result.status).toBe('ACTIVE');
    });

    it('người dùng không tồn tại → 404', async () => {
      repo.findOne.mockResolvedValue(null);

      await expect(service.unlockUser(USER_ID)).rejects.toThrow(NotFoundException);
    });
  });

  describe('list', () => {
    it('trả trang đầu kèm nextCursor khi còn dữ liệu, không lộ tài khoản ngân hàng', async () => {
      const rows = [
        makeUser({ id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', email: 'admin@example.com' }),
        makeUser({ id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' }),
        makeUser({ id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' })
      ];
      const qb = makeQueryBuilder(rows);
      repo.createQueryBuilder.mockReturnValue(qb as unknown as SelectQueryBuilder<UserEntity>);

      const page = await service.list({ limit: 2 });

      expect(qb.take).toHaveBeenCalledWith(3);
      expect(page.items.map((u) => u.id)).toEqual([rows[0].id, rows[1].id]);
      expect(page.items.map((u) => u.isAdmin)).toEqual([true, false]);
      expect(page.nextCursor).toBe(encodeIdCursor(rows[1].id));
      expect(Object.keys(page.items[0])).not.toEqual(
        expect.arrayContaining(['bankCode', 'bankAccountNo', 'bankAccountName', 'passwordHash'])
      );
    });

    it('có từ khóa thì lọc không phân biệt dấu theo tên hoặc email', async () => {
      const qb = makeQueryBuilder([]);
      repo.createQueryBuilder.mockReturnValue(qb as unknown as SelectQueryBuilder<UserEntity>);

      const page = await service.list({ q: 'tú', limit: 20 });

      expect(qb.where).toHaveBeenCalledTimes(1);
      expect(page).toEqual({ items: [], nextCursor: null });
    });
  });
});
