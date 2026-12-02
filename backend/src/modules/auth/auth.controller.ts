import { Body, Controller, HttpCode, HttpStatus, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle, ThrottlerGuard } from '@nestjs/throttler';
import { SwaggerDoc } from 'src/shared/utils';
import { Request } from 'express';
import { AuthService } from './auth.service';
import { CurrentUser } from './decorators/current-user.decorator';
import { DemoSignInDto } from './dto/demo-sign-in.dto';
import { GoogleSignInDto } from './dto/google-sign-in.dto';
import { SignOutDto } from './dto/sign-out.dto';
import { UserEntity } from './entities/user.entity';
import { JwtAuthGuard, JwtRefreshGuard } from './guards/jwt-auth.guard';
import { RefreshJwtPayload } from './strategies/jwt-refresh.strategy';
import { ResponseMessage } from 'src/common/decorators/response-message.decorator';

@ApiTags('auth')
@ApiBearerAuth()
@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('google')
  @HttpCode(HttpStatus.OK)
  @UseGuards(ThrottlerGuard)
  // Google tự xác thực (không đoán mật khẩu được) nên nới cho Wi-Fi chung / CGNAT nhiều người cùng một IP.
  @Throttle({ default: { limit: 60, ttl: 60_000 } })
  @SwaggerDoc({ summary: 'Đăng nhập bằng Google ID Token' })
  googleSignIn(@Body() dto: GoogleSignInDto) {
    return this.authService.googleSignIn(dto.idToken);
  }

  @Post('demo')
  @HttpCode(HttpStatus.OK)
  @UseGuards(ThrottlerGuard)
  @SwaggerDoc({ summary: 'Đăng nhập demo bằng email/mật khẩu (chỉ cho tài khoản seed)' })
  @ResponseMessage('Đăng nhập thành công')
  demoSignIn(@Body() dto: DemoSignInDto) {
    return this.authService.demoSignIn(dto.email, dto.password);
  }

  /**
   * Luồng: JwtRefreshGuard → JwtRefreshStrategy.validate() → req.user = RefreshJwtPayload
   * Strategy đã verify chữ ký + expiry — service chỉ còn kiểm tra revocation trong DB.
   * raw token vẫn cần để hash và tìm bản ghi trong refresh_tokens.
   */
  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  @UseGuards(JwtRefreshGuard)
  @SwaggerDoc({ summary: 'Xoay vòng refresh token — cấp access + refresh token mới' })
  refresh(@Req() req: Request & { user: RefreshJwtPayload }, @Body() dto: SignOutDto) {
    // req.user đã được strategy validate — truyền luôn xuống service, không decode lại
    return this.authService.refresh(dto.refreshToken, req.user);
  }

  @Post('sign-out')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({ summary: 'Đăng xuất — thu hồi refresh token hiện tại' })
  @ResponseMessage('Đăng xuất thành công')
  signOut(@Body() dto: SignOutDto) {
    return this.authService.signOut(dto.refreshToken);
  }

  @Post('sign-out-all')
  @HttpCode(HttpStatus.NO_CONTENT)
  @UseGuards(JwtAuthGuard)
  @SwaggerDoc({ summary: 'Đăng xuất mọi thiết bị — thu hồi toàn bộ refresh token' })
  signOutAll(@CurrentUser() user: UserEntity) {
    return this.authService.signOutAll(user.id);
  }
}
