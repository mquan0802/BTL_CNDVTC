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
