import { NotFoundException } from '@nestjs/common';
import type { Response } from 'express';
import { AppLinksController, appLinkUrl } from './app-links.controller';

const fakeRes = () => {
  const res = { body: '', type: jest.fn(), send: jest.fn() };
  res.type.mockReturnValue(res);
  res.send.mockImplementation((html: string) => (res.body = html));
  return res;
};

describe('AppLinksController', () => {
  const controller = new AppLinksController();

  it('trang lời mời chuyển sang scheme splitmate của app', () => {
    const res = fakeRes();
    controller.invite('abc_-123', res as unknown as Response);
    expect(res.type).toHaveBeenCalledWith('html');
    expect(res.body).toContain('content="0;url=splitmate://app/invite/abc_-123"');
    expect(res.body).toContain('href="splitmate://app/invite/abc_-123"');
  });

  it('chặn token có ký tự lạ (không cho chèn HTML)', () => {
    expect(() => controller.invite('"><script>', fakeRes() as unknown as Response)).toThrow(NotFoundException);
  });

  it('trang kết bạn chuyển sang scheme splitmate của app', () => {
    const res = fakeRes();
    controller.friend('8f14e45f-ceea-467f-a0e6-1c5e2b2a7d11', res as unknown as Response);
    expect(res.body).toContain('splitmate://app/friend/8f14e45f-ceea-467f-a0e6-1c5e2b2a7d11');
  });

  it('link chia sẻ là https/http trỏ vào trang trung gian', () => {
    expect(appLinkUrl('invite', 'tok')).toMatch(/^https?:\/\/[^/]+\/api\/v1\/l\/invite\/tok$/);
  });
});
