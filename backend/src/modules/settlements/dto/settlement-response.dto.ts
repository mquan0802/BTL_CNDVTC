import { ApiProperty } from '@nestjs/swagger';
import { SettlementEntity, SettlementPaymentMethod } from '../entities/settlement.entity';
import { SETTLEMENT_STATUSES, SettlementStatus } from '../settlement-rules';

export class SettlementResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() groupId: string;
  @ApiProperty({ description: 'group_member_id của người trả' }) payerMemberId: string;
  @ApiProperty({ description: 'group_member_id của người nhận' }) payeeMemberId: string;
  @ApiProperty({ description: 'MoneyString — số tiền đã yêu cầu, không bao giờ đổi (QĐ-G)' }) amount: string;
  @ApiProperty({
    type: String,
    nullable: true,
    description: 'MoneyString — số thực nhận do ngân hàng báo về; NULL với thanh toán thủ công'
  })
  actualAmount: string | null;
  @ApiProperty({ enum: ['MANUAL', 'GATEWAY'] }) paymentMethod: SettlementPaymentMethod;
  @ApiProperty({ enum: SETTLEMENT_STATUSES }) status: SettlementStatus;
  @ApiProperty() createdByMemberId: string;
  @ApiProperty({ type: String, format: 'date-time', nullable: true }) confirmedAt: Date | null;
  @ApiProperty({ type: String, format: 'date-time' }) createdAt: Date;
}

export function toSettlementResponse(s: SettlementEntity): SettlementResponseDto {
  return {
    id: s.id,
    groupId: s.groupId,
    payerMemberId: s.payerMemberId,
    payeeMemberId: s.payeeMemberId,
    amount: s.amount,
    actualAmount: s.actualAmount,
    paymentMethod: s.paymentMethod,
    status: s.status,
    createdByMemberId: s.createdByMemberId,
    confirmedAt: s.confirmedAt,
    createdAt: s.createdAt
  };
}
