import { Body, Controller, Headers, HttpCode, HttpStatus, Post, RawBodyRequest, Req, UseGuards } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Throttle, ThrottlerGuard } from '@nestjs/throttler';
import { Request } from 'express';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { SwaggerDoc } from 'src/shared/utils';
import { BankNotificationsService } from './bank-notifications.service';
import { BankEventOutcome } from './constants/bank-event.constant';
import { BankNotificationDto } from './dto/bank-notification.dto';

/** Ba kết quả máy nên xoá khỏi hàng đợi kèm ghi nhật ký cục bộ thay vì coi là thành công (Mục 4.2). */
const REJECTED_OUTCOMES: Partial<Record<BankEventOutcome, { status: HttpStatus; message: string }>> = {
  PARSE_FAILED: {
    status: HttpStatus.UNPROCESSABLE_ENTITY,
    message: 'Không đọc được số tiền từ thông báo — đã báo quản trị, có thể xác nhận thủ công'
  },
  UNKNOWN_REF_CODE: { status: HttpStatus.NOT_FOUND, message: 'Mã tham chiếu không thuộc thanh toán nào' },
  NOT_OWNER: {
    status: HttpStatus.CONFLICT,
    message: 'Thiết bị này không thuộc đúng bên (nhận hoặc trả) của thanh toán'
  }
};

// Endpoint này cố ý KHÔNG dùng JwtAuthGuard. Người gửi là NotificationListenerService bên Kotlin,
// chạy cả khi Flutter engine đã chết, nên không với tới được JWT. Danh tính do X-Device-Id + chữ
// ký HMAC đảm nhiệm — xem Mục 3.3 và QĐ-F′ của spec cổng lắng nghe thông báo ngân hàng.
@ApiTags('payments')
@Controller('payments/bank-notifications')
export class BankNotificationsController {
  constructor(private readonly bankNotificationsService: BankNotificationsService) {}

  @Post()
  @HttpCode(HttpStatus.OK)
  // Endpoint công khai: chặn spam theo IP thật (ThrottlerModule global ở AuthModule). Máy gặp 429 thì giữ sự kiện và
  // thử lại sau như lỗi 5xx; 60/phút dư cho một máy xả hàng đợi tuần tự.
  @UseGuards(ThrottlerGuard)
  @Throttle({ default: { limit: 60, ttl: 60_000 } })
  @SwaggerDoc({
    summary: 'Nhận một thông báo ngân hàng đã ký từ thiết bị lắng nghe (không JWT)',
    description:
      'Header: X-Device-Id, X-Timestamp (epoch giây của LẦN GỬI NÀY), X-Signature = hex(HMAC-SHA256(' +
      'X-Timestamp + "." + thân thô, deviceSecret)). 200 cả khi trùng — máy dừng thử lại.',
    bodyType: BankNotificationDto
  })
  async receive(
    @Req() req: RawBodyRequest<Request>,
    @Headers('x-device-id') deviceId: string | undefined,
    @Headers('x-timestamp') timestamp: string | undefined,
    @Headers('x-signature') signature: string | undefined,
    @Body() body: BankNotificationDto
  ) {
    if (!req.rawBody) {
      throw new Error('Chưa bật rawBody: true lúc NestFactory.create — không kiểm được chữ ký');
    }
    const outcome = await this.bankNotificationsService.receive({
      deviceId,
      timestamp,
      signature,
      rawBody: req.rawBody,
      body
    });
    // Lớp 0–2 hỏng thì receive đã ném 401 — tới đây deviceId là thiết bị hợp lệ, sự kiện đã được nhận.
    const userIds = await this.bankNotificationsService.partyUserIds(body.rawText, deviceId);
    const rejection = REJECTED_OUTCOMES[outcome];
    if (rejection) throw new BusinessException(outcome, rejection.message, rejection.status, { userIds });
    return { outcome, userIds };
  }
}
