import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AnnouncementsService } from './announcements.service';
import {
  AnnouncementResponseDto,
  CreateAnnouncementDto,
  ListAnnouncementsQueryDto,
  ScheduleAnnouncementDto,
  UpdateAnnouncementDto
} from './dto/announcement.dto';

const ID = { name: 'id', type: String };

/** Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12 Mục 5). */
@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/announcements')
export class AdminAnnouncementsController {
  constructor(private readonly announcements: AnnouncementsService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Danh sách theo trạng thái, tối đa 50 (admin)',
    responseType: AnnouncementResponseDto,
    isArray: true
  })
  list(@Query() query: ListAnnouncementsQueryDto) {
    return this.announcements.list(query.status);
  }

  @Post()
  @SwaggerDoc({
    summary: 'Tạo nháp (admin)',
    bodyType: CreateAnnouncementDto,
    responseType: AnnouncementResponseDto,
    status: 201
  })
  create(@CurrentUser() user: UserEntity, @Body() dto: CreateAnnouncementDto) {
    return this.announcements.create(user.id, dto);
  }

  @Patch(':id')
  @SwaggerDoc({
    summary: 'Sửa tiêu đề / nội dung khi còn nháp hoặc đã hẹn — đã gửi thì 409 (admin)',
    bodyType: UpdateAnnouncementDto,
    responseType: AnnouncementResponseDto,
    params: [ID]
  })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateAnnouncementDto) {
    return this.announcements.update(id, dto);
  }

  @Delete(':id')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Xoá nháp — đã hẹn thì bỏ hẹn trước (admin)', status: 204, params: [ID] })
  remove(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.remove(id);
  }

  @Post(':id/schedule')
  @HttpCode(200)
  @SwaggerDoc({
    summary: 'Hẹn / đổi giờ gửi — giờ ở quá khứ thì 400 ANNOUNCEMENT_SEND_AT_PAST (admin)',
    bodyType: ScheduleAnnouncementDto,
    responseType: AnnouncementResponseDto,
    params: [ID]
  })
  schedule(@Param('id', ParseUUIDPipe) id: string, @Body() dto: ScheduleAnnouncementDto) {
    return this.announcements.schedule(id, dto.sendAt);
  }

  @Post(':id/unschedule')
  @HttpCode(200)
  @SwaggerDoc({ summary: 'Bỏ hẹn, về nháp (admin)', responseType: AnnouncementResponseDto, params: [ID] })
  unschedule(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.unschedule(id);
  }

  /** 202: đã nhận việc, việc ghi hộp thư + đẩy chạy nền; số đếm có sau (spec Mục 5). */
  @Post(':id/send')
  @HttpCode(202)
  @SwaggerDoc({
    summary: 'Gửi ngay — đã gửi (kể cả vừa gửi theo lịch) thì 409 ANNOUNCEMENT_ALREADY_SENT (admin)',
    responseType: AnnouncementResponseDto,
    status: 202,
    params: [ID]
  })
  send(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.sendNow(id);
  }
}
