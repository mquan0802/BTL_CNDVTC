import { HttpException, HttpStatus } from '@nestjs/common';

/**
 * Ngoại lệ nghiệp vụ dùng chung.
 *
 * Khác với HttpException thông thường, lớp này bắt buộc kèm một `errorCode`
 * dạng chuỗi ổn định (ví dụ 'EXPENSE_LOCKED'). Ứng dụng di động dựa vào mã này
 * để hiển thị thông báo phù hợp, thay vì so sánh chuỗi tiếng Việt vốn hay đổi.
 *
 * Mỗi module tự định nghĩa danh sách mã lỗi của mình rồi ném ngoại lệ:
 *
 *   throw new BusinessException('EXPENSE_LOCKED', 'Khoản chi đã bị khóa');
 *
 * Mặc định trả về HTTP 400. Truyền tham số thứ ba khi cần mã trạng thái khác.
 */
export class BusinessException extends HttpException {
  constructor(
    public readonly errorCode: string,
    message: string,
    status: HttpStatus = HttpStatus.BAD_REQUEST,
    public readonly details?: unknown,
  ) {
    super({ errorCode, message, details }, status);
  }
}
