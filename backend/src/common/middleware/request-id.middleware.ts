import { randomUUID } from 'crypto';
import { NextFunction, Request, Response } from 'express';

/**
 * Gắn mã truy vết cho mỗi request.
 *
 * Nếu phía gọi đã gửi header `x-request-id` thì giữ nguyên, ngược lại sinh mới.
 * Mã này xuất hiện trong mọi dòng log và trong thân phản hồi lỗi, nên khi người
 * dùng báo lỗi kèm mã, ta lọc log ra đúng một request để xem chuyện gì đã xảy ra.
 *
 * Đăng ký bằng app.use() trong main.ts để áp dụng cho mọi đường dẫn.
 */
export function requestIdMiddleware(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  const requestId = (req.headers['x-request-id'] as string) || randomUUID();
  req.headers['x-request-id'] = requestId;
  res.setHeader('x-request-id', requestId);
  next();
}
