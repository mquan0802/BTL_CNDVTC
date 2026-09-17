import { Global, Module } from '@nestjs/common';
import { APP_FILTER, APP_INTERCEPTOR } from '@nestjs/core';
import { AllExceptionsFilter } from '../common/filters/all-exceptions.filter';
import { LoggingInterceptor } from '../common/interceptors/logging.interceptor';
import { TransformInterceptor } from '../common/interceptors/transform.interceptor';
import { CloudinaryModule } from './cloudinary/cloudinary.module';

/**
 * Đăng ký hạ tầng dùng chung (filter, interceptor...) một lần duy nhất,
 * tách khỏi AppModule để module gốc chỉ còn lo ghép các module nghiệp vụ.
 */
@Global()
@Module({
  imports: [CloudinaryModule],
  providers: [
    {
      provide: APP_FILTER,
      useClass: AllExceptionsFilter
    },
    {
      provide: APP_INTERCEPTOR,
      useClass: LoggingInterceptor
    },
    {
      provide: APP_INTERCEPTOR,
      useClass: TransformInterceptor
    }
  ],
  exports: [CloudinaryModule]
})
export class SharedModule {}
