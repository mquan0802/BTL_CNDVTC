import { Injectable } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';

/** Bảo vệ route bằng Access Token. Dùng: @UseGuards(JwtAuthGuard) */
@Injectable()
export class JwtAuthGuard extends AuthGuard('jwt') {}

/** Dùng riêng cho endpoint /auth/refresh — xác thực Refresh Token. */
@Injectable()
export class JwtRefreshGuard extends AuthGuard('jwt-refresh') {}
