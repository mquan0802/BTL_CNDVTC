import { Body, Controller, Delete, Get, HttpCode, Param, Post, Put, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  NotificationSettingsResponseDto,
  RegisterDeviceTokenDto,
  UpdateNotificationSettingsDto
} from './dto/notification.dto';
import { NotificationSettingsService } from './notification-settings.service';

@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class NotificationSettingsController {
  constructor(private readonly settings: NotificationSettingsService) {}

  @Get('notification-settings')
  @SwaggerDoc({
    summary: 'Ma trận bật/tắt thông báo theo (kênh, loại); `mandatory` = không tắt được',
    responseType: NotificationSettingsResponseDto
  })
  get(@CurrentUser() user: UserEntity) {
    return this.settings.getSettings(user.id);
  }

  @Put('notification-settings')
  @HttpCode(204)
  @SwaggerDoc({
    summary: 'Cập nhật bật/tắt. Tắt loại bắt buộc → 400 NOTIFICATION_TYPE_MANDATORY',
    bodyType: UpdateNotificationSettingsDto
  })
  async update(@CurrentUser() user: UserEntity, @Body() dto: UpdateNotificationSettingsDto): Promise<void> {
    await this.settings.updateSettings(user.id, dto);
  }

  @Post('device-tokens')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Đăng ký token FCM của thiết bị (upsert theo token)', bodyType: RegisterDeviceTokenDto })
  async register(@CurrentUser() user: UserEntity, @Body() dto: RegisterDeviceTokenDto): Promise<void> {
    await this.settings.registerToken(user.id, dto);
  }

  // `token` nằm trong NON_UUID_PARAM_NAMES của UuidParamsGuard nên không bị chặn vì không phải UUID.
  @Delete('device-tokens/:token')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Huỷ đăng ký token — gọi khi đăng xuất', params: [{ name: 'token', type: String }] })
  async unregister(@CurrentUser() user: UserEntity, @Param('token') token: string): Promise<void> {
    await this.settings.unregisterToken(user.id, token);
  }
}
