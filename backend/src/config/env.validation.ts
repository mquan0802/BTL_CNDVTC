import * as Joi from 'joi';
import { APP_ENV } from '../common/constants';

/**
 * Schema kiểm tra biến môi trường.
 *
 * Ứng dụng sẽ KHÔNG khởi động nếu thiếu hoặc sai biến môi trường.
 * Điều này giúp phát hiện lỗi cấu hình ngay lúc chạy lệnh start,
 * thay vì để lỗi xuất hiện giữa chừng khi đã có người dùng thật.
 */
export const envValidationSchema = Joi.object({
  NODE_ENV: Joi.string().valid(APP_ENV.DEVELOPMENT, APP_ENV.TEST, APP_ENV.PRODUCTION).default(APP_ENV.DEVELOPMENT),
  PORT: Joi.number().port().default(3000),
  API_PREFIX: Joi.string().default('api/v1'),

  DB_HOST: Joi.string().required(),
  DB_PORT: Joi.number().port().default(5432),
  DB_USERNAME: Joi.string().required(),
  DB_PASSWORD: Joi.string().allow('').required(),
  DB_NAME: Joi.string().required(),
  DB_SYNCHRONIZE: Joi.boolean().default(false),
  DB_LOGGING: Joi.boolean().default(false),

  LOG_LEVEL: Joi.string().valid('error', 'warn', 'log', 'debug', 'verbose').default('log'),

  CORS_ORIGIN: Joi.string().default('*'),

  GOOGLE_CLIENT_ID: Joi.string().required(),
  JWT_ACCESS_SECRET: Joi.string().min(32).required(),
  JWT_REFRESH_SECRET: Joi.string().min(32).required(),

  CLOUDINARY_CLOUD_NAME: Joi.string().required(),
  CLOUDINARY_API_KEY: Joi.string().required(),
  CLOUDINARY_API_SECRET: Joi.string().required(),

  ADMIN_EMAILS: Joi.string().allow('').default('')
});
