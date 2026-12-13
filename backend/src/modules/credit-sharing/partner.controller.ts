import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiSecurity, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CreditSharingService } from './credit-sharing.service';
import {
  ConsentResponseDto,
  CreateConsentRequestDto,
  CreditProfileResponseDto,
  ProfileQueryDto
} from './dto/credit-sharing.dto';
import { PartnerKeyGuard, type PartnerRequest } from './partner-key.guard';

/** Phía tổ chức tín dụng (eKYC EK-03), xác thực bằng header `X-Partner-Key`. */
@ApiTags('partner')
@ApiSecurity('partner-key')
@UseGuards(PartnerKeyGuard)
@Controller('partner')
export class PartnerController {
  constructor(private readonly creditSharingService: CreditSharingService) {}

  @Post('consent-requests')
  @SwaggerDoc({
    summary: 'Xin xem hồ sơ uy tín của một người dùng; người dùng nhận thông báo để đồng ý hoặc từ chối',
    bodyType: CreateConsentRequestDto,
    responseType: ConsentResponseDto,
    status: 201
  })
  request(@Req() req: PartnerRequest, @Body() dto: CreateConsentRequestDto) {
    return this.creditSharingService.requestConsent(req.lender, dto);
  }

  @Get('consents/:id/profile')
  @SwaggerDoc({
    summary: 'Đọc hồ sơ uy tín theo đồng ý đã ký',
    description:
      '403 `CONSENT_NOT_APPROVED` / `CONSENT_REVOKED` / `CONSENT_EXPIRED` / `SCOPE_NOT_GRANTED`. Mỗi lần đọc được ' +
      'ghi vào nhật ký để người dùng thấy ai đã xem hồ sơ của họ.',
    responseType: CreditProfileResponseDto
  })
  profile(@Req() req: PartnerRequest, @Param('id') id: string, @Query() query: ProfileQueryDto) {
    return this.creditSharingService.readProfile(req.lender, id, query.scope);
  }
}
