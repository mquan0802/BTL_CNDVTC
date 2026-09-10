import { CallHandler, ExecutionContext, Injectable, NestInterceptor } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { Request, Response } from 'express';
import { Observable, map } from 'rxjs';
import { RESPONSE_MESSAGE_KEY } from '../decorators/response-message.decorator';

/**
 * Cấu trúc phản hồi thành công thống nhất cho toàn bộ API,
 * đối xứng với ErrorResponseBody của AllExceptionsFilter.
 */
export interface SuccessResponseBody<T> {
  statusCode: number;
  message?: string;
  data: T;
  path: string;
  timestamp: string;
  requestId?: string;
}

@Injectable()
export class TransformInterceptor<T> implements NestInterceptor<T, SuccessResponseBody<T>> {
  constructor(private readonly reflector: Reflector) {}

  intercept(context: ExecutionContext, next: CallHandler<T>): Observable<SuccessResponseBody<T>> {
    if (context.getType() !== 'http') {
      return next.handle() as unknown as Observable<SuccessResponseBody<T>>;
    }

    const http = context.switchToHttp();
    const request = http.getRequest<Request>();
    const response = http.getResponse<Response>();
    const requestId = request.headers['x-request-id'] as string | undefined;
    const message = this.reflector.getAllAndOverride<string | undefined>(RESPONSE_MESSAGE_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);

    return next.handle().pipe(
      map((data) => ({
        statusCode: response.statusCode,
        message,
        data,
        path: request.url,
        timestamp: new Date().toISOString(),
        requestId,
      })),
    );
  }
}
