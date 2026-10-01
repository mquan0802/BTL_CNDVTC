const { execSync } = require('node:child_process');

/**
 * Chạy migration THẬT lên DB test trước khi test tích hợp (nên index QT-18, CHECK,
 * FK đều giống production). Cố ý ghi đè DB_* bằng TEST_DB_* và tắt SSL để không
 * bao giờ đụng DB trong .env của app.
 */
module.exports = async () => {
  const env = {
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
      'Không chạy được migration lên DB test. Đã chạy `npm run test:db:up` chưa (Docker phải đang bật)?',
      { cause: error }
    );
  }
};
