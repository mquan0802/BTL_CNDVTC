import { Body, Controller, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreditSharingService } from './credit-sharing.service';
import { ConsentResponseDto, DemoConsentRequestDto } from './dto/credit-sharing.dto';

/** Bản demo chưa có tổ chức tín dụng thật: admin gửi yêu cầu thay "Công ty Tài chính Demo" (thiết kế 5.5). */
@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/credit-sharing')
export class AdminCreditSharingController {
  constructor(private readonly creditSharingService: CreditSharingService) {}

  @Post('demo-requests')
  @SwaggerDoc({
    summary: 'Gửi yêu cầu xem hồ sơ thử từ "Công ty Tài chính Demo" tới một người dùng',
    bodyType: DemoConsentRequestDto,
    responseType: ConsentResponseDto,
    status: 201
  })
  sendDemo(@Body() dto: DemoConsentRequestDto) {
    return this.creditSharingService.requestDemo(dto.userEmail, dto.scope);
  }
}
