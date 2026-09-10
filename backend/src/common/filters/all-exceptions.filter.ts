import { ArgumentsHost, Catch, ExceptionFilter, HttpException, HttpStatus, Logger } from '@nestjs/common';
import { Request, Response } from 'express';
import { BusinessException } from '../exceptions/business.exception';

/**
 * Cấu trúc phản hồi lỗi thống nhất cho toàn bộ API.
 *
 * Ứng dụng di động luôn nhận đúng một dạng thân phản hồi khi có lỗi,
 * bất kể lỗi đến từ đâu — nhờ vậy phía Flutter chỉ cần một hàm xử lý lỗi.
 */
export interface ErrorResponseBody {
  statusCode: number;
  errorCode: string;
  message: string;
  details?: unknown;
  path: string;
  timestamp: string;
  requestId?: string;
}

/**
 * Bắt MỌI ngoại lệ chưa được xử lý trong ứng dụng.
 *
 * Nguyên tắc: không bao giờ để lộ stack trace hay thông tin nội bộ ra ngoài.
 * Lỗi 5xx được ghi log đầy đủ ở phía máy chủ, nhưng chỉ trả về thông báo chung
 * cho phía gọi.
 */
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger(AllExceptionsFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();
    const requestId = request.headers['x-request-id'] as string | undefined;

    const { status, errorCode, message, details } = this.parse(exception);

    const body: ErrorResponseBody = {
      statusCode: status,
      errorCode,
      message,
      details,
      path: request.url,
      timestamp: new Date().toISOString(),
      requestId
    };

    if (status >= Number(HttpStatus.INTERNAL_SERVER_ERROR)) {
      // Lỗi phía máy chủ: ghi log đầy đủ kèm stack để còn truy vết.
      this.logger.error(
        `${request.method} ${request.url} -> ${status} [${requestId ?? '-'}]`,
        exception instanceof Error ? exception.stack : String(exception)
      );
    } else {
      // Lỗi phía người gọi: ghi mức warn, không cần stack.
      this.logger.warn(`${request.method} ${request.url} -> ${status} ${errorCode} [${requestId ?? '-'}]`);
    }

    response.status(status).json(body);
  }

  private parse(exception: unknown): {
    status: number;
    errorCode: string;
    message: string;
    details?: unknown;
  } {
    if (exception instanceof BusinessException) {
      const payload = exception.getResponse() as {
        errorCode: string;
        message: string;
        details?: unknown;
      };
      return {
        status: exception.getStatus(),
        errorCode: payload.errorCode,
        message: payload.message,
        details: payload.details
      };
    }

    if (exception instanceof HttpException) {
      const status = exception.getStatus();
      const payload = exception.getResponse();

      // ValidationPipe trả về { message: string[], error: string, statusCode }
      if (typeof payload === 'object' && payload !== null) {
        const record = payload as Record<string, unknown>;
        const rawMessage = record.message;
        return {
          status,
          errorCode: this.defaultErrorCode(status),
          message: Array.isArray(rawMessage)
            ? 'Dữ liệu gửi lên không hợp lệ'
            : typeof rawMessage === 'string'
              ? rawMessage
              : exception.message,
          details: Array.isArray(rawMessage) ? rawMessage : undefined
        };
      }

      return {
        status,
        errorCode: this.defaultErrorCode(status),
        message: String(payload)
      };
    }

    return {
      status: HttpStatus.INTERNAL_SERVER_ERROR,
      errorCode: 'INTERNAL_SERVER_ERROR',
      message: 'Đã có lỗi xảy ra, vui lòng thử lại sau'
    };
  }

  private defaultErrorCode(status: number): string {
    const map: Record<number, string> = {
      [HttpStatus.BAD_REQUEST]: 'BAD_REQUEST',
      [HttpStatus.UNAUTHORIZED]: 'UNAUTHORIZED',
      [HttpStatus.FORBIDDEN]: 'FORBIDDEN',
      [HttpStatus.NOT_FOUND]: 'NOT_FOUND',
      [HttpStatus.CONFLICT]: 'CONFLICT',
      [HttpStatus.UNPROCESSABLE_ENTITY]: 'UNPROCESSABLE_ENTITY',
      [HttpStatus.TOO_MANY_REQUESTS]: 'TOO_MANY_REQUESTS'
    };
    return map[status] ?? 'INTERNAL_SERVER_ERROR';
  }
}
