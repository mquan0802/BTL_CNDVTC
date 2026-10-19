import { ApiProperty } from '@nestjs/swagger';
import { PaymentIntentEntity } from '../entities/payment-intent.entity';

export class PaymentIntentResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() settlementId: string;
  @ApiProperty({ example: 'BTL7K3M4X' }) refCode: string;
  @ApiProperty({ description: 'Chuỗi VietQR chuẩn EMVCo, quét được bằng app ngân hàng thật' }) qrPayload: string;
  @ApiProperty({ type: String, format: 'date-time', nullable: true }) expiresAt: Date | null;
}

export function toPaymentIntentResponse(entity: PaymentIntentEntity): PaymentIntentResponseDto {
  return {
    id: entity.id,
    settlementId: entity.settlementId,
    refCode: entity.refCode,
    qrPayload: entity.qrPayload,
    expiresAt: entity.expiresAt
  };
}
