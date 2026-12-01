import { CallHandler, ExecutionContext, Injectable, Logger, NestInterceptor } from '@nestjs/common';
import { Request, Response } from 'express';
import { Observable, tap } from 'rxjs';

/**
 * Ghi log mọi request thành công kèm thời gian xử lý.
 *
 * Request lỗi đã được AllExceptionsFilter ghi log, nên ở đây chỉ quan tâm
 * nhánh thành công để tránh ghi trùng hai lần cho cùng một request.
 * Bỏ qua `/health` (Render dò liên tục); `/health/db` vẫn ghi.
 */
@Injectable()
export class LoggingInterceptor implements NestInterceptor {
  private readonly logger = new Logger('HTTP');

  intercept(context: ExecutionContext, next: CallHandler): Observable<unknown> {
    if (context.getType() !== 'http') {
      return next.handle();
    }

    const http = context.switchToHttp();
    const request = http.getRequest<Request>();
    // Render gọi /health vài giây một lần để kiểm tra sức khoẻ — ghi log thì ngập log thật.
    if (request.path.endsWith('/health')) {
      return next.handle();
    }
    const response = http.getResponse<Response>();
    const requestId = request.headers['x-request-id'] as string | undefined;
    const startedAt = Date.now();

    return next.handle().pipe(
      tap(() => {
        const duration = Date.now() - startedAt;
        this.logger.log(
          `${request.method} ${request.originalUrl} -> ${response.statusCode} ${duration}ms [${requestId ?? '-'}]`
        );
      })
    );
  }
}
