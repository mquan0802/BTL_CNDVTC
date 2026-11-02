import 'reflect-metadata';
import { config as loadEnv } from 'dotenv';
import { DataSource } from 'typeorm';

loadEnv();

/**
 * DataSource dành riêng cho TypeORM CLI (tạo và chạy migration).
 *
 * Ứng dụng lúc chạy KHÔNG dùng file này — nó dùng DatabaseModule.
 * Hai nơi phải luôn trỏ tới cùng một cơ sở dữ liệu và cùng thư mục migration.
 *
 * Các lệnh thường dùng:
 *   npm run migration:create -- src/database/migrations/TenMigration
 *   npm run migration:generate -- src/database/migrations/TenMigration
 *   npm run migration:run
 *   npm run migration:revert
 */
export default new DataSource({
  type: 'postgres',
  ...(process.env.DATABASE_URL
    ? { url: process.env.DATABASE_URL }
    : {
        host: process.env.DB_HOST ?? 'localhost',
        port: parseInt(process.env.DB_PORT ?? '5432', 10),
        username: process.env.DB_USERNAME ?? 'postgres',
        password: process.env.DB_PASSWORD ?? 'postgres',
        database: process.env.DB_NAME ?? 'split_mate'
      }),
  ssl: process.env.DB_SSL === 'true' || !!process.env.DATABASE_URL ? { rejectUnauthorized: false } : false,

  // Entity do từng module tự khai báo, đặt cạnh module của mình.
  entities: ['src/**/*.entity.ts'],
  migrations: ['src/database/migrations/*.ts'],

  // Schema luôn được thay đổi bằng migration, không bao giờ bằng synchronize.
  synchronize: false
});
