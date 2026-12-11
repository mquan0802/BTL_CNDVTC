import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsIn,
  IsInt,
  IsISO8601,
  IsOptional,
  IsString,
  MaxLength,
  IsUUID,
  Max,
  Min
} from 'class-validator';

export class OpenHiddenGroupDto {
  @ApiProperty({ type: [String], description: 'user_id các bạn cùng ghi khoản (1–20 người, không gồm chính mình)' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(20)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  memberUserIds: string[];
}

export class OpenHiddenGroupResponseDto {
  @ApiProperty()
  groupId: string;
}

export class HiddenGroupRefDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ description: 'Tên các thành viên lúc tạo' })
  name: string;

  @ApiProperty()
  memberCount: number;
}

export class FriendDebtResponseDto {
  @ApiProperty()
  friendId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({
    description: 'MoneyString có dấu. Dương: bạn nợ mình; âm: mình nợ bạn; "0": cân bằng',
    example: '150000'
  })
  netAmount: string;

  @ApiProperty({ type: [HiddenGroupRefDto] })
  groups: HiddenGroupRefDto[];
}

export class DebtBookExpensesQueryDto {
  @ApiPropertyOptional({ description: 'Số dòng mỗi trang (1-50, mặc định 20)', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;

  @ApiPropertyOptional({ description: 'nextCursor của trang trước' })
  @IsOptional()
  @IsString()
  cursor?: string;

  @ApiPropertyOptional({ enum: ['me', 'others'], description: 'me: khoản mình trả; others: khoản bạn bè trả' })
  @IsOptional()
  @IsIn(['me', 'others'])
  paidBy?: 'me' | 'others';

  @ApiPropertyOptional({ description: 'Tìm theo tên khoản chi, không phân biệt dấu và hoa thường' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  q?: string;

  @ApiPropertyOptional({ description: 'Ngày chi từ (ISO 8601, tính cả mốc này)', example: '2026-11-01T00:00:00+07:00' })
  @IsOptional()
  @IsISO8601()
  from?: string;

  @ApiPropertyOptional({
    description: 'Ngày chi tới (ISO 8601, KHÔNG tính mốc này)',
    example: '2026-12-01T00:00:00+07:00'
  })
  @IsOptional()
  @IsISO8601()
  to?: string;
}

export class DebtBookExpenseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  groupId: string;

  @ApiProperty()
  spentAt: string;

  @ApiProperty()
  title: string;

  @ApiProperty()
  amount: string;

  @ApiProperty()
  payerName: string;

  @ApiProperty()
  paidByMe: boolean;

  @ApiProperty({ type: [String], description: 'Thành viên nhóm trừ mình' })
  otherMemberNames: string[];

  @ApiProperty({ description: 'Phần chia của mình ("0" nếu không chịu)' })
  myShare: string;

  @ApiProperty({ enum: ['ACTIVE', 'LOCKED', 'PENDING_APPROVAL', 'REJECTED'] })
  status: string;
}

export class DebtBookExpensePageDto {
  @ApiProperty({ type: [DebtBookExpenseDto] })
  items: DebtBookExpenseDto[];

  @ApiProperty({ nullable: true, type: String })
  nextCursor: string | null;
}
