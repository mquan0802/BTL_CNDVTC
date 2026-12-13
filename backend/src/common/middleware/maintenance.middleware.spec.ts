import type { Request, Response } from 'express';

import { maintenanceMiddleware } from './maintenance.middleware';

function run(enabled: boolean, path = '/api/v1/users/me') {
  const req = { headers: {}, path, url: path } as Request;
  const res = { status: jest.fn().mockReturnThis(), json: jest.fn() };
  const next = jest.fn();
  maintenanceMiddleware(enabled, 'Đang nâng cấp, quay lại sau 22h')(req, res as unknown as Response, next);
  return { res, next };
}

describe('maintenanceMiddleware', () => {
  it.each([
    ['API thường', '/api/v1/users/me'],
    ['đường app hỏi lúc mở (/health/app)', '/api/v1/health/app']
  ])('bật thì chặn %s bằng 503 MAINTENANCE kèm lời nhắn', (_, path) => {
    const { res, next } = run(true, path);
    expect(next).not.toHaveBeenCalled();
    expect(res.status).toHaveBeenCalledWith(503);
    expect(res.json).toHaveBeenCalledWith(
      expect.objectContaining({ errorCode: 'MAINTENANCE', message: 'Đang nâng cấp, quay lại sau 22h' })
    );
  });

  it.each([
    ['tắt', false, '/api/v1/users/me'],
    ['health check của Render (kể cả khi bật)', true, '/api/v1/health']
  ])('cho qua khi %s', (_, enabled, path) => {
    const { res, next } = run(enabled, path);
    expect(next).toHaveBeenCalled();
    expect(res.status).not.toHaveBeenCalled();
  });
});
