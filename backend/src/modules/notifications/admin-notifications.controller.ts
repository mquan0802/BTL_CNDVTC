import { Body, Controller, Get, HttpCode, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  CreateNotificationChannelDto,
  NotificationChannelResponseDto,
  UpdateNotificationChannelDto
} from './dto/notification-channel.dto';
import { BroadcastNotificationDto } from './dto/notification.dto';
import { NotificationChannelsService } from './notification-channels.service';
import { NotificationsService } from './notifications.service';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin')
export class AdminNotificationsController {
  constructor(
    private readonly channels: NotificationChannelsService,
    private readonly notifications: NotificationsService
  ) {}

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

  /**
   * 202: phần hộp thư đã ghi xong và con số trả về là SỐ THẬT, nhưng phần push thì mới chỉ xếp hàng —
   * dispatcher gửi sau. Thay khối placeholder "Đẩy thông báo" ở Mục 7.10 spec hệ thống.
   */
  @Post('notifications/broadcast')
  @HttpCode(202)
  @SwaggerDoc({
    summary: 'Gửi thông báo hệ thống tới mọi người dùng đang hoạt động (admin)',
    bodyType: BroadcastNotificationDto
  })
  broadcast(@Body() dto: BroadcastNotificationDto) {
    return this.notifications.broadcast(dto.title, dto.body);
  }
}
