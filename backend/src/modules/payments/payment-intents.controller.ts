import { Controller, HttpCode, HttpStatus, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { PaymentIntentResponseDto, toPaymentIntentResponse } from './dto/payment-intent-response.dto';
import { PaymentIntentsService } from './payment-intents.service';

const SETTLEMENT_ID_PARAM = {
  name: 'id',
  description: 'UUID của thanh toán',
  type: 'string',
  format: 'uuid',
  example: '33333333-3333-4333-8333-333333333333'
};

@ApiTags('payments')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('settlements')
export class PaymentIntentsController {
  constructor(private readonly service: PaymentIntentsService) {}

  @Post(':id/payment-intent')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Người trả tạo mã VietQR để thanh toán trong hệ thống',
    description:
      'Idempotent: gọi lại trên cùng một thanh toán trả về đúng mã đã tạo, không sinh mã mới. ' +
      '`?refresh=true` thu hồi mã đang hiệu lực và sinh mã khác (QR cũ không còn được coi là đang chờ thanh toán).',
    responseType: PaymentIntentResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async createOrGet(@CurrentUser() user: UserEntity, @Param('id') id: string, @Query('refresh') refresh?: string) {
    return toPaymentIntentResponse(await this.service.createOrGet(id, user.id, refresh === 'true'));
  }
}
