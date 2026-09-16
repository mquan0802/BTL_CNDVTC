import { createParamDecorator, ExecutionContext } from '@nestjs/common';
import { UserEntity } from '../entities/user.entity';

/**
 * Lấy user hiện tại từ request sau khi đã qua JwtAuthGuard.
 * Dùng: @CurrentUser() user: UserEntity
 */
export const CurrentUser = createParamDecorator((_data: unknown, ctx: ExecutionContext): UserEntity => {
  const request = ctx.switchToHttp().getRequest<{ user: UserEntity }>();
  return request.user;
});
