import * as bcrypt from 'bcrypt';
import { Repository } from 'typeorm';
import dataSource from '../data-source';
import { UserEntity } from '../../modules/auth/entities/user.entity';

const DEMO_EMAIL = 'dtu0707@gmail.com';
const DEMO_PASSWORD = 'nguyenthiduyen';
const DEMO_USERNAME = 'dtu0707';

export async function seedDemoUser(repository: Repository<UserEntity>): Promise<UserEntity> {
  const existingUser = await repository.findOne({ where: { email: DEMO_EMAIL } });
  const passwordHash = await bcrypt.hash(DEMO_PASSWORD, 10);

  if (existingUser) {
    existingUser.passwordHash = passwordHash;
    existingUser.username = DEMO_USERNAME;
    existingUser.status = 'ACTIVE';
    return repository.save(existingUser);
  }

  const user = repository.create({
    email: DEMO_EMAIL,
    googleId: null,
    passwordHash,
    username: DEMO_USERNAME,
    avatarUrl: null,
    status: 'ACTIVE',
    bankCode: null,
    bankAccountNo: null,
    bankAccountName: null
  });

  return repository.save(user);
}

if (require.main === module) {
  void dataSource
    .initialize()
    .then(async () => {
      const user = await seedDemoUser(dataSource.getRepository(UserEntity));
      console.log(`Seeded demo user: ${user.email}`);
    })
    .catch((error: unknown) => {
      console.error('Failed to seed demo user:', error);
      process.exitCode = 1;
    })
    .finally(async () => {
      if (dataSource.isInitialized) {
        await dataSource.destroy();
      }
    });
}
