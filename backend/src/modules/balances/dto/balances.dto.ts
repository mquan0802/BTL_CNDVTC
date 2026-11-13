import { ApiProperty } from '@nestjs/swagger';

export class MemberBalanceDto {
  @ApiProperty({ description: 'group_member_id của thành viên' })
  memberId: string;

  @ApiProperty({
    description: 'Thông tin người dùng (nếu vẫn còn là thành viên hoặc có thể tra cứu)',
    nullable: true,
    type: () => Object
  })
  user: {
    userId: string;
    displayName: string;
    avatarUrl: string | null;
  } | null;

  @ApiProperty({
    description: 'Số dư MoneyString (có thể âm). Dương = nhóm còn nợ người đó; Âm = người đó còn nợ nhóm',
    example: '150000'
  })
  balance: string;

  @ApiProperty({ description: 'True nếu người này đã rời nhóm nhưng còn lịch sử công nợ' })
  historicalOnly: boolean;
}

export class GroupBalancesResponseDto {
  @ApiProperty({ type: [MemberBalanceDto] })
  balances: MemberBalanceDto[];

  @ApiProperty({ description: 'Tổng số dư (kiểm tra QT-02: phải luôn bằng "0")' })
  sumCheck: string;
}

export class SettlementSuggestionDto {
  @ApiProperty({ description: 'group_member_id người trả (số dư âm)' })
  fromMemberId: string;

  @ApiProperty({ description: 'group_member_id người nhận (số dư dương)' })
  toMemberId: string;

  @ApiProperty({ description: 'Số tiền cần trả (MoneyString, nguyên dương)' })
  amount: string;
}

export class SettlementSuggestionsResponseDto {
  @ApiProperty({ type: [SettlementSuggestionDto] })
  suggestions: SettlementSuggestionDto[];
}

export class PayableItemDto {
  @ApiProperty({ description: 'UUID nhóm' })
  groupId: string;

  @ApiProperty({ example: 'Nhóm Đà Lạt' })
  groupName: string;

  @ApiProperty({ description: 'group_member_id người nhận (khớp toMemberId của gợi ý thanh toán)' })
  memberId: string;

  @ApiProperty({ example: 'Hà' })
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'Số tiền mình cần trả (MoneyString, nguyên dương)', example: '200000' })
  amount: string;
}

export class PayablePageDto {
  @ApiProperty({ type: [PayableItemDto] })
  items: PayableItemDto[];

  @ApiProperty({ example: 1 })
  page: number;

  @ApiProperty({ example: 20 })
  limit: number;

  @ApiProperty({ description: 'Tổng số dòng trên mọi trang', example: 5 })
  total: number;

  @ApiProperty({ description: 'Tổng tiền mình cần trả trên mọi trang (MoneyString)', example: '450000' })
  totalAmount: string;
}
