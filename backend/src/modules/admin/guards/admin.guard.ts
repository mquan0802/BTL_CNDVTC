import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { UserEntity } from '../../auth/entities/user.entity';
import { isAdminEmail } from '../is-admin-email';

/** Dùng sau JwtAuthGuard: @UseGuards(JwtAuthGuard, AdminGuard). */
@Injectable()
export class AdminGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest<{ user?: UserEntity }>();
    if (!isAdminEmail(request.user?.email)) {
      throw new ForbiddenException('Bạn không có quyền quản trị');
    }
    return true;
  }
}
