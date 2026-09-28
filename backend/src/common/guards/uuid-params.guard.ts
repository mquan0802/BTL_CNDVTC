import { BadRequestException, CanActivate, ExecutionContext, Injectable } from '@nestjs/common';
import { isUUID } from 'class-validator';
import { Request } from 'express';

/**
 * Tên tham số đường dẫn không phải UUID — liệt kê một lần ở đây, không cần
 * đánh dấu lại ở từng controller. Thêm route mới có tham số dạng khác
 * (không phải UUID) thì thêm tên vào đây.
 */
const NON_UUID_PARAM_NAMES = new Set(['token', 'publicId']);

/**
 * Chặn sớm mọi tham số đường dẫn sai định dạng UUID, trước khi guard hay
 * service nào khác kịp query DB với giá trị đó (tránh lỗi Postgres thô như
 * "invalid input syntax for type uuid"). Đăng ký qua APP_GUARD ở AppModule
 * nên chạy trước cả JwtAuthGuard và GroupMembershipGuard, áp dụng cho mọi
 * route hiện tại lẫn route thêm sau này mà không cần khai báo gì thêm.
 */
@Injectable()
export class UuidParamsGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest<Request>();

    for (const [name, value] of Object.entries(request.params)) {
      if (NON_UUID_PARAM_NAMES.has(name)) continue;
      if (!isUUID(value)) {
        throw new BadRequestException(`Tham số '${name}' phải là UUID hợp lệ`);
      }
    }
    return true;
  }
}
