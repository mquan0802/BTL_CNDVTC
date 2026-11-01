const { execSync } = require('node:child_process');
require('dotenv').config();

/**
 * Chạy migration THẬT trước khi test tích hợp (nên index QT-18, CHECK, FK đều giống
 * production), lên ĐÚNG DB mà `src/test-support/integration-module.ts` sẽ kết nối:
 *
 * - `.env` có `DATABASE_URL` → DB đó (hiện là Neon của dự án). Người dùng chọn chạy test trên
 *   DB thật vì nó chưa có dữ liệu thật (2026-10-27); test để lại dữ liệu rác ở đó.
 * - Không có → Postgres test trong Docker (`npm run test:db:up`), qua TEST_DB_*.
 *
 * `data-source.ts` luôn ưu tiên `DATABASE_URL`, nên chỉ cần ghi đè DB_* cho nhánh Docker.
 */
module.exports = async () => {
  const useDatabaseUrl = !!process.env.DATABASE_URL;
  const env = useDatabaseUrl
    ? process.env
    : {
        ...process.env,
        DB_HOST: process.env.TEST_DB_HOST ?? 'localhost',
        DB_PORT: process.env.TEST_DB_PORT ?? '5433',
        DB_USERNAME: process.env.TEST_DB_USERNAME ?? 'postgres',
        DB_PASSWORD: process.env.TEST_DB_PASSWORD ?? 'postgres',
        DB_NAME: process.env.TEST_DB_NAME ?? 'group_expense_test',
        DB_SSL: 'false'
      };
  try {
    execSync('npm run migration:run', { stdio: 'inherit', env });
  } catch (error) {
    throw new Error(
      useDatabaseUrl
        ? 'Không chạy được migration lên DB trong DATABASE_URL — kiểm tra kết nối mạng và chuỗi kết nối.'
        : 'Không chạy được migration lên DB test. Đã chạy `npm run test:db:up` chưa (Docker phải đang bật)?',
      { cause: error }
    );
  }
};
