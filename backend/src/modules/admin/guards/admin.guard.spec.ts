import { ForbiddenException } from '@nestjs/common';
import { AdminGuard } from './admin.guard';

jest.mock('../../../config/env', () => ({
  env: { admin: { emails: ['admin@example.com'] } }
}));

function makeContext(email: string | undefined) {
  return {
    switchToHttp: () => ({
      getRequest: () => ({ user: email ? { email } : undefined })
    })
  } as unknown as Parameters<AdminGuard['canActivate']>[0];
}

describe('AdminGuard', () => {
  let guard: AdminGuard;

  beforeEach(() => {
    guard = new AdminGuard();
  });

  it('cho phép email có trong danh sách admin, không phân biệt hoa thường', () => {
    expect(guard.canActivate(makeContext('Admin@Example.com'))).toBe(true);
  });

  it('từ chối email không có trong danh sách admin', () => {
    expect(() => guard.canActivate(makeContext('user@example.com'))).toThrow(ForbiddenException);
  });

  it('từ chối khi request không có user (chưa qua JwtAuthGuard)', () => {
    expect(() => guard.canActivate(makeContext(undefined))).toThrow(ForbiddenException);
  });
});
