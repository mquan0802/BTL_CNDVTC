import { Body, Controller, ForbiddenException, Get, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { isAdminEmail } from '../admin/is-admin-email';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  CreateFeedbackDto,
  FeedbackListResponseDto,
  FeedbackResponseDto,
  ListFeedbackQueryDto
} from './dto/feedback.dto';
import { FeedbackService } from './feedback.service';

@ApiTags('feedback')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('feedback')
export class FeedbackController {
  constructor(private readonly feedbackService: FeedbackService) {}

  @Post()
  @SwaggerDoc({
    summary: 'Gửi phản hồi và đánh giá (1–5 sao, nhãn, lời nhắn)',
    bodyType: CreateFeedbackDto,
    responseType: FeedbackResponseDto,
    status: 201
  })
  create(@CurrentUser() user: UserEntity, @Body() dto: CreateFeedbackDto) {
    // Admin là người đọc phản hồi, không phải người chấm điểm app.
    if (isAdminEmail(user.email)) throw new ForbiddenException('Tài khoản quản trị không gửi đánh giá');
    return this.feedbackService.create(user.id, dto);
  }
}

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/feedback')
export class AdminFeedbackController {
  constructor(private readonly feedbackService: FeedbackService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Kho phản hồi, mới nhất trước, lọc theo sao/nhãn (admin)',
    responseType: FeedbackListResponseDto
  })
  list(@Query() query: ListFeedbackQueryDto) {
    return this.feedbackService.list(query);
  }
}
