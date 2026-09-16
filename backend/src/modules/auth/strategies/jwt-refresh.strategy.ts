import { Injectable, UnauthorizedException } from '@nestjs/common';
import { PassportStrategy } from '@nestjs/passport';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { env } from 'src/config/env';

export interface RefreshJwtPayload {
  sub: string;
  tokenId: string;
}

/**
 * Strategy xác thực Refresh Token — chỉ dùng cho endpoint /auth/refresh.
 * Verify chữ ký JWT; bước kiểm tra revocation trong DB do AuthService đảm nhận.
 */
@Injectable()
export class JwtRefreshStrategy extends PassportStrategy(Strategy, 'jwt-refresh') {
  constructor() {
    super({
      jwtFromRequest: ExtractJwt.fromBodyField('refreshToken'),
      ignoreExpiration: false,
      secretOrKey: env.auth.jwt.refreshSecret,
      passReqToCallback: false
    });
  }

  validate(payload: RefreshJwtPayload): RefreshJwtPayload {
    if (!payload.sub || !payload.tokenId) {
      throw new UnauthorizedException('Refresh token không hợp lệ');
    }
    return payload;
  }
}
