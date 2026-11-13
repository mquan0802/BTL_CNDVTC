import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ArrayMaxSize, ArrayMinSize, ArrayUnique, Equals, IsArray, IsOptional, IsUUID } from 'class-validator';

export const MAX_REMIND_IDS = 100;

/** Gửi đúng MỘT trong hai trường — service chặn trường hợp có cả hai hoặc không có trường nào. */
export class RemindDebtorsDto {
  @ApiPropertyOptional({
    type: [String],
    description: `UUID thành viên cần nhắc (1–${MAX_REMIND_IDS}, không trùng). Không gửi cùng \`all\`.`
  })
  @IsOptional()
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(MAX_REMIND_IDS)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  debtorMemberIds?: string[];

  @ApiPropertyOptional({
    description: 'true = nhắc mọi người đang nợ mình. Không gửi cùng `debtorMemberIds`.',
    example: true
  })
  @IsOptional()
  @Equals(true)
  all?: boolean;
}

export class DebtorItemDto {
  @ApiProperty({ description: 'UUID thành viên đang nợ mình' })
  memberId: string;

  @ApiProperty({ example: 'Hà' })
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'MoneyString — số tiền người này cần trả mình theo gợi ý thanh toán', example: '500000' })
  amount: string;

  @ApiProperty({ description: 'Mình đã nhắc người này hôm nay (giờ VN)' })
  remindedToday: boolean;
}

export class DebtorPageDto {
  @ApiProperty({ type: [DebtorItemDto] })
  items: DebtorItemDto[];

  @ApiProperty({ example: 1 })
  page: number;

  @ApiProperty({ example: 20 })
  limit: number;

  @ApiProperty({ description: 'Tổng số người đang nợ mình', example: 12 })
  total: number;
}

export class RemindDebtorsResultDto {
  @ApiProperty({ type: [String], description: 'Đã gửi nhắc' })
  sent: string[];

  @ApiProperty({ type: [String], description: 'Mình đã nhắc hôm nay rồi — không gửi lại' })
  alreadyReminded: string[];

  @ApiProperty({ type: [String], description: 'Không còn nợ mình / không thuộc nhóm / chính mình — bỏ qua' })
  notOwing: string[];
}
