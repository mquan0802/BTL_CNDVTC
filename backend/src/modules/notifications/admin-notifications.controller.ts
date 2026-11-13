import { Body, Controller, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  CreateNotificationChannelDto,
  NotificationChannelResponseDto,
  UpdateNotificationChannelDto
} from './dto/notification-channel.dto';
import { NotificationChannelsService } from './notification-channels.service';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin')
export class AdminNotificationsController {
  constructor(private readonly channels: NotificationChannelsService) {}

  @Get('notification-channels')
  @SwaggerDoc({
    summary: 'Mọi kênh thông báo kể cả kênh đang tắt (admin)',
    responseType: NotificationChannelResponseDto,
    isArray: true
  })
  listChannels() {
    return this.channels.listAll();
  }

  @Post('notification-channels')
  @SwaggerDoc({
    summary: 'Thêm kênh — key phải có adapter trong mã, nếu không 400 NOTIFICATION_CHANNEL_NO_ADAPTER (admin)',
    bodyType: CreateNotificationChannelDto,
    responseType: NotificationChannelResponseDto,
    status: 201
  })
  createChannel(@Body() dto: CreateNotificationChannelDto) {
    return this.channels.create(dto);
  }

  @Patch('notification-channels/:id')
  @SwaggerDoc({
    summary: 'Đổi nhãn / bật-tắt / thứ tự của kênh — key không đổi được (admin)',
    bodyType: UpdateNotificationChannelDto,
    responseType: NotificationChannelResponseDto,
    params: [{ name: 'id', type: String }]
  })
  updateChannel(@Param('id') id: string, @Body() dto: UpdateNotificationChannelDto) {
    return this.channels.update(id, dto);
  }
}
