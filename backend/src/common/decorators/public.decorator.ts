import { SetMetadata } from '@nestjs/common';

/**
 * Đánh dấu route không yêu cầu xác thực.
 *
 * Chỉ là metadata — cần một guard xác thực toàn cục đọc IS_PUBLIC_KEY
 * này để thực sự bỏ qua kiểm tra token (sẽ thêm khi có module auth).
 */
export const IS_PUBLIC_KEY = 'isPublic';
export const Public = () => SetMetadata(IS_PUBLIC_KEY, true);
