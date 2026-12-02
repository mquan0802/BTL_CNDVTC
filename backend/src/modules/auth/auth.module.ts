import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { ThrottlerModule } from '@nestjs/throttler';
import { TypeOrmModule } from '@nestjs/typeorm';
import type { Request } from 'express';
import { env } from 'src/config/env';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { RefreshTokenEntity } from './entities/refresh-token.entity';
import { UserEntity } from './entities/user.entity';
import { JwtAuthGuard, JwtRefreshGuard } from './guards/jwt-auth.guard';
import { JwtRefreshStrategy } from './strategies/jwt-refresh.strategy';
import { JwtStrategy } from './strategies/jwt.strategy';

// Chặn spam đăng nhập theo IP. Render đặt Cloudflare phía trước: req.ip là IP proxy (mọi người chung một xô),
// còn X-Forwarded-For giả được. CF-Connecting-IP do Cloudflare ghi đè nên đúng IP thật; chạy local thì không có → req.ip.
// ponytail: đếm trong bộ nhớ một tiến trình — chạy nhiều instance thì cần storage Redis.
// Module global: route khác (vd. cổng nhận thông báo ngân hàng) cũng dùng ThrottlerGuard + @Throttle riêng.
export const LoginThrottlerModule = ThrottlerModule.forRoot({
  throttlers: [{ ttl: 60_000, limit: 10 }],
  getTracker: (req) => (req as Request).header('cf-connecting-ip') ?? (req as Request).ip ?? '',
  errorMessage: (ctx) =>
    ctx.switchToHttp().getRequest<Request>().path.includes('/auth/')
      ? 'Bạn thử đăng nhập quá nhiều lần, vui lòng đợi 1 phút rồi thử lại'
      : 'Bạn gửi quá nhiều lần, vui lòng đợi 1 phút rồi thử lại'
});

@Module({
  imports: [
    TypeOrmModule.forFeature([UserEntity, RefreshTokenEntity]),
    PassportModule,
    // Đồng bộ vì env đã sẵn sàng khi module load — không cần async
    JwtModule.register({ secret: env.auth.jwt.accessSecret }),
    LoginThrottlerModule
  ],
  controllers: [AuthController],
  providers: [AuthService, JwtStrategy, JwtRefreshStrategy, JwtAuthGuard, JwtRefreshGuard],
  exports: [AuthService, JwtAuthGuard, JwtRefreshGuard]
})
export class AuthModule {}
