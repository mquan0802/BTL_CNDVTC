/**
 * Gom toàn bộ biến môi trường về một nơi có kiểu rõ ràng.
 *
 * Ở mọi nơi khác trong mã nguồn, hãy đọc cấu hình qua ConfigService
 * (ví dụ: configService.get('database.host')) thay vì đọc thẳng
 * process.env — nhờ vậy chỉ có duy nhất một chỗ cần sửa khi đổi cấu hình.
 */
export default () => ({
  app: {
    env: process.env.NODE_ENV ?? 'development',
    port: parseInt(process.env.PORT ?? '3000', 10),
    apiPrefix: process.env.API_PREFIX ?? 'api/v1',
    corsOrigin: process.env.CORS_ORIGIN ?? '*',
  },
  database: {
    host: process.env.DB_HOST ?? 'localhost',
    port: parseInt(process.env.DB_PORT ?? '5432', 10),
    username: process.env.DB_USERNAME ?? 'postgres',
    password: process.env.DB_PASSWORD ?? 'postgres',
    database: process.env.DB_NAME ?? 'group_expense',
    synchronize: process.env.DB_SYNCHRONIZE === 'true',
    logging: process.env.DB_LOGGING === 'true',
  },
  log: {
    level: process.env.LOG_LEVEL ?? 'log',
  },
});
