import { Body, Controller, Delete, HttpCode, HttpStatus, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { SwaggerDoc } from 'src/shared/utils';
import { RegisterPushDeviceDto } from './dto/register-push-device.dto';
import { PushNotificationsService } from './push-notifications.service';

@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users/me/push-tokens')
export class PushTokensController {
  constructor(private readonly notificationsService: PushNotificationsService) {}

  @Post()
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Đăng ký hoặc cập nhật token FCM của thiết bị hiện tại',
    bodyType: RegisterPushDeviceDto,
    status: 204
  })
  async register(@CurrentUser() user: UserEntity, @Body() dto: RegisterPushDeviceDto): Promise<void> {
    await this.notificationsService.registerDevice(user.id, dto.token, dto.platform);
  }

  @Delete()
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Gỡ tất cả thiết bị nhận push của tài khoản hiện tại', status: 204 })
  async unregister(@CurrentUser() user: UserEntity): Promise<void> {
    await this.notificationsService.unregisterAllDevices(user.id);
  }
}
