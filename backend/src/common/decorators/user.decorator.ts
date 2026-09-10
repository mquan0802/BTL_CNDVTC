import { ExecutionContext, createParamDecorator } from '@nestjs/common';
import { Request } from 'express';

/**
 * Lấy user hiện tại từ request.user — do guard xác thực JWT gắn vào
 * (sẽ thêm khi có module auth). Truyền tên field để lấy đúng field đó,
 * ví dụ @User('id').
 */
export const User = createParamDecorator((field: string | undefined, ctx: ExecutionContext) => {
  const request = ctx.switchToHttp().getRequest<Request & { user?: Record<string, unknown> }>();
  const user = request.user;
  return field ? user?.[field] : user;
});
