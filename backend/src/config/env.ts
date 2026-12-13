import * as dotenv from 'dotenv';
import { APP_ENV } from '../common/constants';

// Load .env trước khi đọc process.env — an toàn khi gọi nhiều lần (idempotent).
// ConfigModule của NestJS cũng gọi dotenv.config(), hai lần không xung đột.
dotenv.config();

/**
 * Nguồn sự thật duy nhất cho toàn bộ cấu hình từ biến môi trường.
 *
 * Dùng ở mọi nơi:
 *   import { env } from 'src/config/env';
 *   env.auth.jwt.accessSecret
 *
 * Không cần ConfigService, không cần process.env rải rác.
 */
export const env = {
  app: {
    nodeEnv: process.env.NODE_ENV ?? APP_ENV.DEVELOPMENT,
    port: parseInt(process.env.PORT ?? '3000', 10),
    apiPrefix: process.env.API_PREFIX ?? 'api/v1',
    corsOrigin: process.env.CORS_ORIGIN ?? '*',
    // Gốc URL công khai để dựng link chia sẻ (lời mời nhóm, kết bạn). Render tự đặt
    // RENDER_EXTERNAL_URL cho mỗi web service nên khi deploy không cần khai thêm.
    publicUrl: (
      process.env.PUBLIC_URL ||
      process.env.RENDER_EXTERNAL_URL ||
      `http://localhost:${process.env.PORT || '3000'}`
    ).replace(/\/+$/, ''),
    /** Số build app nhỏ nhất còn được dùng; app cũ hơn nhận 426. 0 = không chặn. */
    minAppBuild: parseInt(process.env.MIN_APP_BUILD || '0', 10),
    /** Link tải bản mới, gửi kèm lỗi 426 để app mở nút "Cập nhật". */
    appUpdateUrl: process.env.APP_UPDATE_URL ?? '',
    /** Bật thì mọi request (trừ /health) nhận 503 MAINTENANCE, app hiện màn bảo trì. */
    maintenanceMode: process.env.MAINTENANCE_MODE === 'true',
    maintenanceMessage:
      process.env.MAINTENANCE_MESSAGE || 'Ứng dụng đang được bảo trì để nâng cấp. Vui lòng quay lại sau.'
  },

  database: {
    // Nếu có DATABASE_URL (connection string, ví dụ Neon) thì dùng luôn nó
    // thay cho các biến DB_HOST/PORT/USERNAME/PASSWORD/NAME rời rạc.
    url: process.env.DATABASE_URL,
    host: process.env.DB_HOST ?? 'localhost',
    port: parseInt(process.env.DB_PORT ?? '5432', 10),
    username: process.env.DB_USERNAME ?? 'postgres',
    password: process.env.DB_PASSWORD ?? 'postgres',
    database: process.env.DB_NAME ?? 'group_expense',
    synchronize: process.env.DB_SYNCHRONIZE === 'true',
    logging: process.env.DB_LOGGING === 'true',
    // DATABASE_URL (Neon) luôn cần SSL; DB_SSL vẫn cho override khi cần.
    ssl: process.env.DB_SSL === 'true' || !!process.env.DATABASE_URL
  },

  auth: {
    jwt: {
      accessSecret: process.env.JWT_ACCESS_SECRET ?? 'change-me-access',
      refreshSecret: process.env.JWT_REFRESH_SECRET ?? 'change-me-refresh',
      /** Thời hạn access token — không đổi, không cần ra env */
      accessExpiresIn: '15m' as const,
      /** Thời hạn refresh token (giây) — nguồn duy nhất cho cả `exp` trong JWT lẫn `expires_at` trong DB */
      refreshExpiresInSeconds: 7 * 24 * 60 * 60
    },
    google: {
      clientId: process.env.GOOGLE_CLIENT_ID ?? ''
    }
  },

  cloudinary: {
    cloudName: process.env.CLOUDINARY_CLOUD_NAME ?? '',
    apiKey: process.env.CLOUDINARY_API_KEY ?? '',
    apiSecret: process.env.CLOUDINARY_API_SECRET ?? '',
    mainFolder: process.env.MAIN_FOLDER_UPLOAD_CLOUDINARY ?? 'group-expense'
  },

  admin: {
    emails: (process.env.ADMIN_EMAILS ?? '')
      .split(',')
      .map((email) => email.trim().toLowerCase())
      .filter((email) => email.length > 0)
  },

  listener: {
    /**
     * Khoá gốc suy ra secret của từng thiết bị lắng nghe (spec cổng lắng nghe, Mục 2.2).
     * Đổi khoá = MỌI máy phải đăng ký lại. Giá trị mặc định chỉ để test chạy được; Joi bắt
     * buộc giá trị thật ở mọi môi trường khởi động app.
     */
    masterKey: process.env.LISTENER_MASTER_KEY ?? 'change-me-listener-master-key-0000',
    /**
     * Tiền tố sinh mã tham chiếu mới (BTL7K3M4X). Đổi được bằng env; tiền tố cũ vẫn được nhận
     * nhờ bảng ref_code_prefixes, và máy học danh sách qua GET /bank-rules/ref-code-prefixes.
     */
    refCodePrefix: process.env.REF_CODE_PREFIX ?? 'BTL'
  },

  identity: {
    /** Giá trị mặc định chỉ để test chạy được; Joi bắt buộc giá trị thật khi khởi động app. */
    masterKey: process.env.IDENTITY_MASTER_KEY ?? 'change-me-identity-master-key-000000',
    provider: (process.env.EKYC_PROVIDER ?? 'mock') as 'mock' | 'local',
    faceMatchThreshold: parseFloat(process.env.EKYC_FACE_MATCH_THRESHOLD ?? '0.8')
  },

  creditSharing: {
    /** Khoá API của đối tác "Công ty Tài chính Demo" (EK-03). Để trống = đối tác demo không gọi API được. */
    demoPartnerApiKey: process.env.PARTNER_DEMO_API_KEY || null
  },

  firebase: {
    /** JSON service account trên một dòng. Thiếu → kênh PUSH tự tắt, API vẫn khởi động (QĐ-11). */
    serviceAccountJson: process.env.FIREBASE_SERVICE_ACCOUNT_JSON ?? ''
  },

  log: {
    level: process.env.LOG_LEVEL ?? 'log',
    /** Bỏ trống → không gửi log lên Better Stack, chỉ ghi console/file như cũ. */
    betterStack: {
      sourceToken: process.env.BETTER_STACK_SOURCE_TOKEN ?? '',
      ingestingHost: process.env.BETTER_STACK_INGESTING_HOST ?? ''
    }
  }
} as const;

/** Kiểu suy ra từ env — dùng khi cần type annotation */
export type AppEnv = typeof env;
