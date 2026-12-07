import type { Request, Response } from 'express';

import { appVersionMiddleware } from './app-version.middleware';

function run(minBuild: number, build?: string) {
  const req = { headers: build === undefined ? {} : { 'x-app-build': build }, url: '/api/v1/users/me' } as Request;
  const res = { status: jest.fn().mockReturnThis(), json: jest.fn() };
  const next = jest.fn();
  appVersionMiddleware(minBuild, 'https://example.com/tai-app')(req, res as unknown as Response, next);
  return { res, next };
}

describe('appVersionMiddleware', () => {
  it('chặn app cũ hơn MIN_APP_BUILD bằng 426 kèm link cập nhật', () => {
    const { res, next } = run(50, '49');
    expect(next).not.toHaveBeenCalled();
    expect(res.status).toHaveBeenCalledWith(426);
    expect(res.json).toHaveBeenCalledWith(
      expect.objectContaining({
        errorCode: 'APP_UPDATE_REQUIRED',
        details: { minBuild: 50, updateUrl: 'https://example.com/tai-app' }
      })
    );
  });

  it.each([
    ['đúng bằng mức tối thiểu', 50, '50'],
    ['mới hơn mức tối thiểu', 50, '51'],
    ['không gửi header (bản build tay, web, webhook)', 50, undefined],
    ['header không phải số', 50, 'abc'],
    ['MIN_APP_BUILD bỏ trống', 0, '1']
  ])('cho qua khi %s', (_, minBuild, build) => {
    const { res, next } = run(minBuild, build);
    expect(next).toHaveBeenCalled();
    expect(res.status).not.toHaveBeenCalled();
  });
});
