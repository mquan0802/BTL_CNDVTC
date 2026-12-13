import { Controller, Get, Headers, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreditSharingService } from './credit-sharing.service';
import { ConsentResponseDto } from './dto/credit-sharing.dto';

/** Phía người dùng (eKYC EK-03): xem yêu cầu, ký đồng ý bằng quét mặt, từ chối, rút lại. */
@ApiTags('credit-sharing')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('credit-sharing/consents')
export class CreditSharingController {
  constructor(private readonly creditSharingService: CreditSharingService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Yêu cầu và đồng ý chia sẻ hồ sơ của tôi, kèm số lần đối tác đã đọc',
    responseType: ConsentResponseDto,
    isArray: true
  })
  list(@CurrentUser() user: UserEntity) {
    return this.creditSharingService.listForUser(user.id);
  }

  @Post(':id/approve')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Ký đồng ý chia sẻ hồ sơ',
    description:
      'Cần header `X-Step-Up-Token` lấy từ `POST /identity/step-up` với `purpose=CONSENT_SIGN`, `subjectId` = id ' +
      'yêu cầu. Thiếu thì 403 `STEP_UP_REQUIRED`.',
    responseType: ConsentResponseDto
  })
  approve(@CurrentUser() user: UserEntity, @Param('id') id: string, @Headers('x-step-up-token') token?: string) {
    return this.creditSharingService.approve(user.id, id, token);
  }

  @Post(':id/decline')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({ summary: 'Từ chối yêu cầu xem hồ sơ', responseType: ConsentResponseDto })
  decline(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return this.creditSharingService.decline(user.id, id);
  }

  @Post(':id/revoke')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Rút lại đồng ý (không cần quét mặt); sau đó đối tác nhận 403 CONSENT_REVOKED',
    responseType: ConsentResponseDto
  })
  revoke(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return this.creditSharingService.revoke(user.id, id);
  }
}
