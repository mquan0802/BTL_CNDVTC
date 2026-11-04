import { Controller, Get, HttpCode, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { NotificationListResponseDto } from './dto/notification.dto';
import { NotificationInboxService } from './notification-inbox.service';

/**
 * Chỉ đánh dấu đã đọc khi người dùng CHỦ ĐỘNG bấm (vào một thông báo, hoặc nút "đánh dấu tất cả").
 * Mở màn hộp thư không tính — như GitHub/Plane/Gmail: huy hiệu là danh sách việc chưa xử lý.
 */
@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly inbox: NotificationInboxService) {}

  @Get()
  @SwaggerDoc({ summary: 'Hộp thư thông báo, mới nhất trước', responseType: NotificationListResponseDto })
  list(@CurrentUser() user: UserEntity, @Query() query: CursorPaginationQueryDto) {
    return this.inbox.list(user.id, query.limit ?? 20, query.cursor);
  }

  @Get('unread-count')
  @SwaggerDoc({ summary: 'Số thông báo chưa đọc — cho huy hiệu trên chuông' })
  async unreadCount(@CurrentUser() user: UserEntity) {
    return { count: await this.inbox.unreadCount(user.id) };
  }

  @Post('read-all')
  @HttpCode(200)
  @SwaggerDoc({ summary: 'Đánh dấu tất cả đã đọc' })
  async readAll(@CurrentUser() user: UserEntity) {
    return { updated: await this.inbox.markAllRead(user.id) };
  }

  @Post(':id/read')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Đánh dấu một thông báo đã đọc', params: [{ name: 'id', type: String }] })
  async markRead(@CurrentUser() user: UserEntity, @Param('id') id: string): Promise<void> {
    await this.inbox.markRead(user.id, id);
  }
}
