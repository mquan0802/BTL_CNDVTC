import { NextFunction, Request, RequestHandler, Response } from 'express';

/**
 * Chế độ bảo trì bật lúc chạy: `MAINTENANCE_MODE=true` thì mọi request nhận 503 `MAINTENANCE`,
 * app thấy mã này thì thay cả app bằng màn bảo trì kèm `message`. Không cần build lại app.
 *
 * Chừa `/health`: Render gọi đường này sau deploy, trả 503 thì Render coi bản mới hỏng
 * và giữ bản cũ — chế độ bảo trì sẽ không bao giờ bật được.
 */
export function maintenanceMiddleware(enabled: boolean, message: string): RequestHandler {
  return (req: Request, res: Response, next: NextFunction): void => {
    if (!enabled || req.path.endsWith('/health')) {
      next();
      return;
    }

    res.status(503).json({
      statusCode: 503,
      errorCode: 'MAINTENANCE',
      message,
      path: req.url,
      timestamp: new Date().toISOString(),
      requestId: req.headers['x-request-id'] as string | undefined
    });
  };
}
