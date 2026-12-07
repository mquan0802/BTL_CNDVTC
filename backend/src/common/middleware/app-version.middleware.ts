import { NextFunction, Request, RequestHandler, Response } from 'express';

/**
 * Bắt buộc cập nhật app: chặn bản app cũ hơn `minBuild` bằng 426 Upgrade Required.
 *
 * App gửi số build CI (`github.run_number`) trong header `x-app-build`. Không có header thì
 * cho qua — đó là bản build tay khi phát triển, bản web, hoặc client khác (webhook ngân hàng).
 * `minBuild` = 0 (bỏ trống `MIN_APP_BUILD`) là tắt hẳn việc chặn.
 *
 * Đăng ký bằng app.use() trong main.ts — chạy trước Nest nên tự trả thân lỗi
 * theo đúng dạng của AllExceptionsFilter.
 */
export function appVersionMiddleware(minBuild: number, updateUrl: string): RequestHandler {
  return (req: Request, res: Response, next: NextFunction): void => {
    const build = Number(req.headers['x-app-build']);
    if (!minBuild || !Number.isInteger(build) || build >= minBuild) {
      next();
      return;
    }

    res.status(426).json({
      statusCode: 426,
      errorCode: 'APP_UPDATE_REQUIRED',
      message: 'Phiên bản ứng dụng đã cũ, vui lòng cập nhật để tiếp tục sử dụng',
      details: { minBuild, updateUrl: updateUrl || undefined },
      path: req.url,
      timestamp: new Date().toISOString(),
      requestId: req.headers['x-request-id'] as string | undefined
    });
  };
}
