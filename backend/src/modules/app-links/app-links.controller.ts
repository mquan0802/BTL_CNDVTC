import { Controller, Get, NotFoundException, Param, Res } from '@nestjs/common';
import { ApiExcludeController } from '@nestjs/swagger';
import type { Response } from 'express';
import { env } from '../../config/env';

/** Scheme app đăng ký với Android/iOS — không được chứa '_' (RFC 3986). */
const APP_SCHEME = 'splitmate';
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

type AppLinkKind = 'invite' | 'friend';

/** Link https chia sẻ ra ngoài — app chat nào cũng cho bấm, khác với scheme riêng của app. */
export const appLinkUrl = (kind: AppLinkKind, id: string): string =>
  `${env.app.publicUrl}/${env.app.apiPrefix}/l/${kind}/${id}`;

const TITLES: Record<AppLinkKind, string> = {
  invite: 'Lời mời vào nhóm',
  friend: 'Lời mời kết bạn'
};

/**
 * Trang trung gian cho link chia sẻ: trình duyệt mở link https → trang này chuyển
 * sang `splitmate://app/<kind>/<id>` để hệ điều hành mở app. Không đọc DB — token
 * có còn hiệu lực hay không do app kiểm khi gọi API xem trước.
 */
@ApiExcludeController()
@Controller('l')
export class AppLinksController {
  @Get('invite/:token')
  invite(@Param('token') token: string, @Res() res: Response): void {
    if (!TOKEN_PATTERN.test(token)) throw new NotFoundException('Liên kết mời không hợp lệ');
    this.send(res, 'invite', token);
  }

  // userId đã được UuidParamsGuard toàn cục kiểm là UUID.
  @Get('friend/:userId')
  friend(@Param('userId') userId: string, @Res() res: Response): void {
    this.send(res, 'friend', userId);
  }

  private send(res: Response, kind: AppLinkKind, id: string): void {
    const appUrl = `${APP_SCHEME}://app/${kind}/${id}`;
    const title = TITLES[kind];
    // Helmet chặn script nội tuyến nên chuyển hướng bằng meta refresh; nút bấm là đường dự phòng
    // khi trình duyệt chặn tự mở app không qua thao tác người dùng.
    res.type('html').send(`<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="0;url=${appUrl}">
<title>${title}</title>
<style>
body{font-family:system-ui,sans-serif;text-align:center;padding:48px 24px;color:#222}
a.btn{display:inline-block;margin:16px 0;padding:14px 28px;background:#2e7d32;color:#fff;border-radius:10px;text-decoration:none;font-weight:600}
small{color:#666}
</style>
</head>
<body>
<h1>${title}</h1>
<p>Đang mở ứng dụng…</p>
<a class="btn" href="${appUrl}">Mở ứng dụng</a>
<p><small>Chưa có ứng dụng? Cài app rồi bấm lại liên kết này.</small></p>
</body>
</html>`);
  }
}
