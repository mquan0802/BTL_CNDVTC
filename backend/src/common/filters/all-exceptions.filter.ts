import { ArgumentsHost, Catch, ExceptionFilter, HttpException, HttpStatus, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Request, Response } from 'express';
import { APP_ENV, type AppEnvironment } from '../constants';
import { QueryFailedError } from 'typeorm';
import { BusinessException } from '../exceptions/business.exception';

const PG_ERROR_MAP: Record<string, { status: number; errorCode: string; message: string }> = {
  '22P02': { status: HttpStatus.BAD_REQUEST, errorCode: 'INVALID_INPUT', message: 'Định dạng dữ liệu không hợp lệ' },
  '22003': { status: HttpStatus.BAD_REQUEST, errorCode: 'NUMERIC_OUT_OF_RANGE', message: 'Số tiền quá lớn' },
  '40P01': {
    status: HttpStatus.CONFLICT,
    errorCode: 'DEADLOCK_DETECTED',
    message: 'Dữ liệu đang được cập nhật, vui lòng thử lại'
  },
  '23503': {
    status: HttpStatus.BAD_REQUEST,
    errorCode: 'REFERENCE_NOT_FOUND',
    message: 'Dữ liệu tham chiếu không tồn tại'
  },
  '23505': { status: HttpStatus.CONFLICT, errorCode: 'DUPLICATE', message: 'Dữ liệu đã tồn tại' }
};

function stringifyUnknown(value: unknown): string {
  if (typeof value === 'string') {
    return value;
  }

  if (value instanceof Error) {
    return value.stack ?? value.message;
  }

  try {
    return JSON.stringify(value) ?? '<unknown>';
  } catch {
    return '<unserializable>';
  }
}

/**
 * Cấu trúc phản hồi lỗi thống nhất cho toàn bộ API.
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
 * Bắt mọi ngoại lệ chưa được xử lý trong ứng dụng.
 */
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger(AllExceptionsFilter.name);

  constructor(private readonly config: ConfigService) {}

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
      this.logger.error(
        `${request.method} ${request.url} -> ${status} [${requestId ?? '-'}]`,
        exception instanceof Error ? exception.stack : stringifyUnknown(exception)
      );
    } else {
      const isProduction = this.config.get<AppEnvironment>('app.nodeEnv') === APP_ENV.PRODUCTION;
      const detailSuffix = isProduction ? '' : ` ${message}${details ? ` ${stringifyUnknown(details)}` : ''}`;
      // 4xx là lỗi phía gọi, không phải sự cố: mức `log` để vẫn thấy trên console nhưng không lên Better Stack (ngưỡng warn).
      this.logger.log(
        `${request.method} ${request.url} -> ${status} ${errorCode} [${requestId ?? '-'}]${detailSuffix}`
      );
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
        message: stringifyUnknown(payload)
      };
    }

    // Lỗi ràng buộc từ Postgres là lỗi dữ liệu đầu vào, không phải lỗi server.
    if (exception instanceof QueryFailedError) {
      const pgCode = (exception.driverError as { code?: string } | undefined)?.code;
      const mapped = pgCode ? PG_ERROR_MAP[pgCode] : undefined;
      if (mapped) {
        return mapped;
      }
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
