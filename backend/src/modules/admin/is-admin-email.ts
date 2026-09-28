import { env } from '../../config/env';

/**
 * Xác thực admin tạm thời bằng `ADMIN_EMAILS` (Mục 7.10). Khi chuyển sang cột
 * `role` trong `users`, chỉ cần đổi hàm này và `AdminGuard`.
 */
export function isAdminEmail(email: string | null | undefined): boolean {
  return !!email && env.admin.emails.includes(email.toLowerCase());
}
