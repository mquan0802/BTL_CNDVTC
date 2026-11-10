import * as bcrypt from 'bcrypt';
import { Repository } from 'typeorm';
import { UserEntity } from '../../modules/auth/entities/user.entity';
import { seedAdminUser, seedDemoUser, seedSampleUsers } from './user.seed';

describe('seedDemoUser', () => {
  it('creates the demo account with a bcrypt password hash when it does not exist', async () => {
    const repository = {
      findOne: jest.fn().mockResolvedValue(null),
      create: jest.fn((data: Partial<UserEntity>) => Object.assign(new UserEntity(), data)),
      save: jest.fn((user: UserEntity) => Promise.resolve(user))
    } as unknown as Repository<UserEntity>;

    const user = await seedDemoUser(repository);

    expect(user.email).toBe('dtu0707@gmail.com');
    expect(user.username).toBe('dtu0707');
    expect(user.status).toBe('ACTIVE');
    expect(user.passwordHash).not.toBe('nguyenthiduyen');
    await expect(bcrypt.compare('nguyenthiduyen', user.passwordHash)).resolves.toBe(true);
  });

  it('updates the existing account instead of creating a duplicate', async () => {
    const existingUser = Object.assign(new UserEntity(), {
      id: 'existing-user-id',
      email: 'dtu0707@gmail.com',
      googleId: 'existing-google-id',
      passwordHash: await bcrypt.hash('old-password', 10),
      username: 'Old Name',
      avatarUrl: null,
      status: 'LOCKED' as const,
      bankCode: null,
      bankAccountNo: null,
      bankAccountName: null,
      createdAt: new Date(),
      updatedAt: new Date()
    });
    const repository = {
      findOne: jest.fn().mockResolvedValue(existingUser),
      create: jest.fn((data: Partial<UserEntity>) => Object.assign(new UserEntity(), data)),
      save: jest.fn((user: UserEntity) => Promise.resolve(user))
    } as unknown as Repository<UserEntity>;

    const user = await seedDemoUser(repository);

    expect(user.id).toBe('existing-user-id');
    expect(user.googleId).toBe('existing-google-id');
    expect(user.username).toBe('dtu0707');
    expect(user.status).toBe('ACTIVE');
    await expect(bcrypt.compare('nguyenthiduyen', user.passwordHash)).resolves.toBe(true);
  });
});

describe('seedAdminUser', () => {
  it('creates the admin account with a bcrypt password hash when it does not exist', async () => {
    const repository = {
      findOne: jest.fn().mockResolvedValue(null),
      create: jest.fn((data: Partial<UserEntity>) => Object.assign(new UserEntity(), data)),
      save: jest.fn((user: UserEntity) => Promise.resolve(user))
    } as unknown as Repository<UserEntity>;

    const user = await seedAdminUser(repository);

    expect(user.email).toBe('dtu161205@gmail.com');
    expect(user.username).toBe('dtu161205');
    expect(user.status).toBe('ACTIVE');
    await expect(bcrypt.compare('nguyenthiduyen', user.passwordHash)).resolves.toBe(true);
  });
});

describe('seedSampleUsers', () => {
  it('creates 5 regular accounts user1..user5', async () => {
    const repository = {
      findOne: jest.fn().mockResolvedValue(null),
      create: jest.fn((data: Partial<UserEntity>) => Object.assign(new UserEntity(), data)),
      save: jest.fn((user: UserEntity) => Promise.resolve(user))
    } as unknown as Repository<UserEntity>;

    const users = await seedSampleUsers(repository);

    expect(users.map((u) => u.email)).toEqual([1, 2, 3, 4, 5].map((n) => `user${n}@example.com`));
    expect(users.every((u) => u.status === 'ACTIVE')).toBe(true);
    await expect(bcrypt.compare('nguyenthiduyen', users[0].passwordHash)).resolves.toBe(true);
  });
});
