import * as bcrypt from 'bcrypt';
import { Repository } from 'typeorm';
import dataSource from '../data-source';
import { UserEntity } from '../../modules/auth/entities/user.entity';

const DEMO_EMAIL = 'dtu0707@gmail.com';
const DEMO_PASSWORD = 'nguyenthiduyen';
const DEMO_USERNAME = 'dtu0707';

const ADMIN_EMAIL = 'dtu161205@gmail.com';
const ADMIN_PASSWORD = 'nguyenthiduyen';
const ADMIN_USERNAME = 'dtu161205';

/** 5 tài khoản thường để thử nhóm, chia tiền, công nợ giữa nhiều người. */
const SAMPLE_USERS: SeedUserParams[] = [1, 2, 3, 4, 5].map((n) => ({
  email: `user${n}@example.com`,
  password: 'nguyenthiduyen',
  username: `user${n}`
}));

interface SeedUserParams {
  email: string;
  password: string;
  username: string;
}

async function seedUser(repository: Repository<UserEntity>, params: SeedUserParams): Promise<UserEntity> {
  const existingUser = await repository.findOne({ where: { email: params.email } });
  const passwordHash = await bcrypt.hash(params.password, 10);

  if (existingUser) {
    existingUser.passwordHash = passwordHash;
    existingUser.username = params.username;
    existingUser.status = 'ACTIVE';
    return repository.save(existingUser);
  }

  const user = repository.create({
    email: params.email,
    googleId: null,
    passwordHash,
    username: params.username,
    avatarUrl: null,
    status: 'ACTIVE',
    bankCode: null,
    bankAccountNo: null,
    bankAccountName: null
  });

  return repository.save(user);
}

/** Tài khoản demo dùng cho `/auth/demo` (Mục 7.1) — giảng viên thử app không phụ thuộc Google. */
export function seedDemoUser(repository: Repository<UserEntity>): Promise<UserEntity> {
  return seedUser(repository, { email: DEMO_EMAIL, password: DEMO_PASSWORD, username: DEMO_USERNAME });
}

/** Tài khoản admin mặc định — email phải khớp `ADMIN_EMAILS` trong `.env` để có cờ `isAdmin` (Mục 7.10). */
export function seedAdminUser(repository: Repository<UserEntity>): Promise<UserEntity> {
  return seedUser(repository, { email: ADMIN_EMAIL, password: ADMIN_PASSWORD, username: ADMIN_USERNAME });
}

export async function seedSampleUsers(repository: Repository<UserEntity>): Promise<UserEntity[]> {
  const users: UserEntity[] = [];
  for (const params of SAMPLE_USERS) {
    users.push(await seedUser(repository, params));
  }
  return users;
}

if (require.main === module) {
  void dataSource
    .initialize()
    .then(async () => {
      const repo = dataSource.getRepository(UserEntity);
      const demoUser = await seedDemoUser(repo);
      console.log(`Seeded demo user: ${demoUser.email}`);
      const adminUser = await seedAdminUser(repo);
      console.log(`Seeded admin user: ${adminUser.email}`);
      const sampleUsers = await seedSampleUsers(repo);
      console.log(`Seeded sample users: ${sampleUsers.map((u) => u.email).join(', ')}`);
    })
    .catch((error: unknown) => {
      console.error('Failed to seed users:', error);
      process.exitCode = 1;
    })
    .finally(async () => {
      if (dataSource.isInitialized) {
        await dataSource.destroy();
      }
    });
}
