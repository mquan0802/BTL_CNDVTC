import { ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import type { RequestHandler } from 'express';
import helmet from 'helmet';
import { inspect } from 'node:util';

import { AppModule } from './app.module';
import { APP_ENV, type AppEnvironment } from './common/constants';
import { AppLogger } from './common/logger/app-logger.service';
import { appVersionMiddleware } from './common/middleware/app-version.middleware';
import { maintenanceMiddleware } from './common/middleware/maintenance.middleware';
import { requestIdMiddleware } from './common/middleware/request-id.middleware';
import { env as appEnv } from './config/env';
import { configureTransactionalContext } from './database/transactional.config';

configureTransactionalContext();

async function bootstrap(): Promise<void> {
  const app = await NestFactory.create(AppModule, {
    // Tạm dùng logger mặc định cho tới khi đọc được cấu hình.
    bufferLogs: true,
    // Giữ bytes gốc của thân yêu cầu ở `req.rawBody`: chữ ký sự kiện ngân hàng tính trên bytes,
    // nối chuỗi lại từ JSON đã parse ra bytes khác và chữ ký LUÔN sai (spec cổng lắng nghe, Mục 4.3).
    rawBody: true
  });

  const config = app.get(ConfigService);
  const env = config.get<AppEnvironment>('app.nodeEnv') ?? APP_ENV.DEVELOPMENT;
  const port = config.get<number>('app.port') ?? 3000;
  const apiPrefix = config.get<string>('app.apiPrefix') ?? 'api/v1';
  const corsOrigin = config.get<string>('app.corsOrigin') ?? '*';

  const isProduction = env === APP_ENV.PRODUCTION;

  // Fail-fast: không cho phép production chạy với CORS mở toang + credentials.
  if (isProduction && corsOrigin === '*') {
    throw new Error('CORS_ORIGIN không được để "*" ở môi trường production khi credentials được bật.');
  }

  // AppLogger được đăng ký trong LoggerModule (qua SharedModule) — lấy đúng
  // instance đã tạo qua DI thay vì tự new, để nơi khác cũng inject được nó.
  const appLogger = app.get(AppLogger);
  app.useLogger(appLogger);

  // Lưới cuối của cổng thông báo (spec Mục 7.3): một promise bị bỏ quên không được phép giết tiến trình API.
  // Không thay thế bốn lớp chặn trong NotificationsService/Dispatcher — chỉ biến "sập" thành "một dòng log".
  // Lưu ý: handler này áp cho MỌI unhandledRejection của tiến trình, không riêng thông báo.
  process.on('unhandledRejection', (reason: unknown) => {
    appLogger.error(
      `Unhandled rejection: ${reason instanceof Error ? reason.message : inspect(reason)}`,
      reason instanceof Error ? reason.stack : undefined,
      'Process'
    );
  });

  const createHelmetMiddleware = helmet as unknown as () => RequestHandler;
  app.use(createHelmetMiddleware());

  // Mã truy vết phải được gắn trước mọi thứ khác để log nào cũng có nó.
  app.use(requestIdMiddleware);
  app.use(appVersionMiddleware(appEnv.app.minAppBuild, appEnv.app.appUpdateUrl));

  app.setGlobalPrefix(apiPrefix);

  app.enableCors({
    origin: corsOrigin === '*' ? true : corsOrigin.split(','),
    credentials: true
  });
  // Sau CORS để bản web cũng đọc được thân 503 và hiện màn bảo trì.
  app.use(maintenanceMiddleware(appEnv.app.maintenanceMode, appEnv.app.maintenanceMessage));

  // Mọi DTO đều được kiểm tra tự động. `whitelist` loại bỏ trường lạ,
  // `forbidNonWhitelisted` báo lỗi nếu phía gọi gửi thừa trường — giúp phát hiện
  // sớm việc ứng dụng di động và backend hiểu khác nhau về hợp đồng API.
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true }
    })
  );

  // Tài liệu API chỉ mở ở môi trường không phải production.
  if (!isProduction) {
    const swaggerConfig = new DocumentBuilder()
      .setTitle('Group Expense API')
      .setDescription('API quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm')
      .setVersion('0.1.0')
      .addBearerAuth()
      .addApiKey({ type: 'apiKey', in: 'header', name: 'X-Partner-Key' }, 'partner-key')
      .build();

    const document = SwaggerModule.createDocument(app, swaggerConfig);
    SwaggerModule.setup(`${apiPrefix}/docs`, app, document);
  }

  app.enableShutdownHooks();

  await app.listen(port, '0.0.0.0');

  appLogger.log(`Backend đang chạy tại http://localhost:${port}/${apiPrefix}`, 'Bootstrap');

  if (!isProduction) {
    appLogger.log(`Tài liệu API: http://localhost:${port}/${apiPrefix}/docs`, 'Bootstrap');
  }
}

bootstrap().catch((err: unknown) => {
  // Logger có thể chưa khởi tạo được (VD: lỗi đọc config, lỗi kết nối DB khi tạo module),
  // nên fallback về console.error để không bao giờ mất lỗi khởi động.

  console.error('Bootstrap thất bại:', err);
  process.exit(1);
});
