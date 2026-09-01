import { LogLevel, ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';

import { AppModule } from './app.module';
import { AppLogger } from './common/logger/app-logger.service';
import { requestIdMiddleware } from './common/middleware/request-id.middleware';

async function bootstrap(): Promise<void> {
  const app = await NestFactory.create(AppModule, {
    // Tạm dùng logger mặc định cho tới khi đọc được cấu hình.
    bufferLogs: true,
  });

  const config = app.get(ConfigService);
  const env = config.get<string>('app.env') ?? 'development';
  const port = config.get<number>('app.port') ?? 3000;
  const apiPrefix = config.get<string>('app.apiPrefix') ?? 'api/v1';
  const corsOrigin = config.get<string>('app.corsOrigin') ?? '*';
  const logLevel = (config.get<string>('log.level') ?? 'log') as LogLevel;

  app.useLogger(new AppLogger(logLevel, env));

  // Mã truy vết phải được gắn trước mọi thứ khác để log nào cũng có nó.
  app.use(requestIdMiddleware);

  app.setGlobalPrefix(apiPrefix);

  app.enableCors({
    origin: corsOrigin === '*' ? true : corsOrigin.split(','),
    credentials: true,
  });

  // Mọi DTO đều được kiểm tra tự động. `whitelist` loại bỏ trường lạ,
  // `forbidNonWhitelisted` báo lỗi nếu phía gọi gửi thừa trường — giúp phát hiện
  // sớm việc ứng dụng di động và backend hiểu khác nhau về hợp đồng API.
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    }),
  );

  // Tài liệu API chỉ mở ở môi trường không phải production.
  if (env !== 'production') {
    const swaggerConfig = new DocumentBuilder()
      .setTitle('Group Expense API')
      .setDescription(
        'API quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm',
      )
      .setVersion('0.1.0')
      .addBearerAuth()
      .build();

    const document = SwaggerModule.createDocument(app, swaggerConfig);
    SwaggerModule.setup(`${apiPrefix}/docs`, app, document);
  }

  app.enableShutdownHooks();

  await app.listen(port);

  const logger = new AppLogger(logLevel, env);
  logger.log(`Backend đang chạy tại http://localhost:${port}/${apiPrefix}`, 'Bootstrap');
  if (env !== 'production') {
    logger.log(
      `Tài liệu API: http://localhost:${port}/${apiPrefix}/docs`,
      'Bootstrap',
    );
  }
}

void bootstrap();
