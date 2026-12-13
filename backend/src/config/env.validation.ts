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
  PUBLIC_URL: Joi.string().uri().allow(''),
  // Bắt buộc cập nhật app: build nhỏ hơn MIN_APP_BUILD nhận 426. Trống = không chặn.
  MIN_APP_BUILD: Joi.number().integer().min(0).empty('').optional(),
  APP_UPDATE_URL: Joi.string().uri().allow('').optional(),
  // Bảo trì: true thì mọi request (trừ /health) nhận 503, app hiện MAINTENANCE_MESSAGE.
  MAINTENANCE_MODE: Joi.boolean().empty('').default(false),
  MAINTENANCE_MESSAGE: Joi.string().allow('').optional(),

  // DATABASE_URL (connection string, ví dụ Neon) thay thế được cho cả 4 biến
  // DB_HOST/USERNAME/PASSWORD/NAME — chỉ bắt buộc 4 biến đó khi không có nó.
  DATABASE_URL: Joi.string().uri(),
  DB_HOST: Joi.string().when('DATABASE_URL', { is: Joi.exist(), then: Joi.optional(), otherwise: Joi.required() }),
  DB_PORT: Joi.number().port().default(5432),
  DB_USERNAME: Joi.string().when('DATABASE_URL', { is: Joi.exist(), then: Joi.optional(), otherwise: Joi.required() }),
  DB_PASSWORD: Joi.string()
    .allow('')
    .when('DATABASE_URL', { is: Joi.exist(), then: Joi.optional(), otherwise: Joi.required() }),
  DB_NAME: Joi.string().when('DATABASE_URL', { is: Joi.exist(), then: Joi.optional(), otherwise: Joi.required() }),
  DB_SYNCHRONIZE: Joi.boolean().default(false),
  DB_LOGGING: Joi.boolean().default(false),
  DB_SSL: Joi.boolean().default(false),

  LOG_LEVEL: Joi.string().valid('error', 'warn', 'log', 'debug', 'verbose').default('log'),
  // Tuỳ chọn: có token thì phải có host, nếu không thư viện ném lỗi lúc gửi log đầu tiên.
  BETTER_STACK_SOURCE_TOKEN: Joi.string().allow('').optional(),
  BETTER_STACK_INGESTING_HOST: Joi.string().when('BETTER_STACK_SOURCE_TOKEN', {
    is: Joi.string().min(1).required(),
    then: Joi.required(),
    otherwise: Joi.optional().allow('')
  }),

  // Tuỳ chọn có chủ ý: dựng môi trường dev, chạy test hay deploy bản chỉ dùng API không nên đòi
  // tài khoản Firebase. Thiếu thì kênh PUSH tự tắt (spec cổng thông báo, QĐ-11).
  FIREBASE_SERVICE_ACCOUNT_JSON: Joi.string().allow('').optional(),

  CORS_ORIGIN: Joi.string().default('*'),

  GOOGLE_CLIENT_ID: Joi.string().required(),
  JWT_ACCESS_SECRET: Joi.string().min(32).required(),
  JWT_REFRESH_SECRET: Joi.string().min(32).required(),

  // Ai có khoá này là suy ra được secret của mọi thiết bị lắng nghe — cùng mức với khoá JWT.
  LISTENER_MASTER_KEY: Joi.string().min(32).required(),
  // Chữ in hoa A–Z, 2–5 ký tự — vừa trường nội dung VietQR. Đổi thì tiền tố cũ vẫn được nhận (bảng ref_code_prefixes).
  REF_CODE_PREFIX: Joi.string()
    .pattern(/^[A-Z]{2,5}$/)
    .default('BTL'),

  CLOUDINARY_CLOUD_NAME: Joi.string().required(),
  CLOUDINARY_API_KEY: Joi.string().required(),
  CLOUDINARY_API_SECRET: Joi.string().required(),

  ADMIN_EMAILS: Joi.string().allow('').default(''),

  // eKYC: suy ra khoá HMAC số CCCD và khoá mã hoá ảnh chân dung tham chiếu. Lộ khoá = lộ dữ liệu sinh trắc.
  IDENTITY_MASTER_KEY: Joi.string().min(32).required(),
  // Chỉ có 'mock' cho bản demo; thêm 'vnpt' / 'fpt' khi có adapter thật.
  EKYC_PROVIDER: Joi.string().valid('mock', 'local').default('mock'),
  EKYC_FACE_MATCH_THRESHOLD: Joi.number().min(0).max(1).default(0.8),
  PARTNER_DEMO_API_KEY: Joi.string().min(32).allow('').optional()
});
