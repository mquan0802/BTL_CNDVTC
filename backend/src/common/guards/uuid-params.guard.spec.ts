import { BadRequestException } from '@nestjs/common';
import { UuidParamsGuard } from './uuid-params.guard';

const VALID_UUID = '11111111-1111-4111-8111-111111111111';

function makeContext(params: Record<string, string>) {
  return {
    switchToHttp: () => ({ getRequest: () => ({ params }) })
  } as unknown as Parameters<UuidParamsGuard['canActivate']>[0];
}

describe('UuidParamsGuard', () => {
  const guard = new UuidParamsGuard();

  it('allows a request whose path params are all valid UUIDs', () => {
    expect(guard.canActivate(makeContext({ id: VALID_UUID, memberId: VALID_UUID }))).toBe(true);
  });

  it('allows a request with no path params', () => {
    expect(guard.canActivate(makeContext({}))).toBe(true);
  });

  it('rejects a malformed id before it can reach a DB query', () => {
    expect(() => guard.canActivate(makeContext({ id: 'not-a-uuid' }))).toThrow(BadRequestException);
  });

  it('skips known non-UUID param names (invite token, Cloudinary publicId)', () => {
    expect(guard.canActivate(makeContext({ token: 'abc123', publicId: 'folder/photo' }))).toBe(true);
  });
});
