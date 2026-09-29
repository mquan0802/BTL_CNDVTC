import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayNotEmpty,
  IsArray,
  IsDateString,
  IsEnum,
  IsInt,
  IsObject,
  IsOptional,
  IsString,
  IsUrl,
  IsUUID,
  Matches,
  MaxLength,
  Min,
  MinLength,
  Validate,
  ValidateNested,
  ValidatorConstraint,
  ValidatorConstraintInterface
} from 'class-validator';
import { isValidMoneyString } from 'src/common/money';
import { SplitTypeDto } from './split-input.dto';
export { SplitTypeDto } from './split-input.dto';

@ValidatorConstraint({ name: 'isMoneyString', async: false })
export class IsMoneyStringConstraint implements ValidatorConstraintInterface {
  validate(value: unknown): boolean {
    return typeof value === 'string' && isValidMoneyString(value);
  }

  defaultMessage(): string {
    return 'amount must be a valid non-negative integer MoneyString (no decimals, no leading zeros except "0")';
  }
}

@ValidatorConstraint({ name: 'isValidSplit', async: false })
export class IsValidSplitConstraint implements ValidatorConstraintInterface {
  validate(value: unknown): boolean {
    if (typeof value !== 'object' || value === null) return false;
    const v = value as { kind?: SplitTypeDto };
    if (typeof v.kind !== 'string') return false;

    switch (v.kind) {
      case SplitTypeDto.EQUAL: {
        const eq = value as { participants?: unknown };
        return (
          Array.isArray(eq.participants) &&
          eq.participants.length > 0 &&
          eq.participants.every((p) => typeof p === 'string')
        );
      }
      case SplitTypeDto.EXACT: {
        const ex = value as { amounts?: unknown };
        return typeof ex.amounts === 'object' && ex.amounts !== null && Object.keys(ex.amounts).length > 0;
      }
      case SplitTypeDto.PERCENTAGE: {
        const pc = value as { percents?: unknown };
        return typeof pc.percents === 'object' && pc.percents !== null && Object.keys(pc.percents).length > 0;
      }
      case SplitTypeDto.SHARE: {
        const sh = value as { shares?: unknown };
        return typeof sh.shares === 'object' && sh.shares !== null && Object.keys(sh.shares).length > 0;
      }
      default:
        return false;
    }
  }

  defaultMessage(): string {
    return 'split must be a valid split object (EQUAL/EXACT/PERCENTAGE/SHARE)';
  }
}

export class CreateExpenseSplitDto {
  @ApiProperty({
    enum: SplitTypeDto,
    description: 'Kiểu chia: EQUAL (đều), EXACT (số tiền cụ thể), PERCENTAGE (phần trăm), SHARE (số suất)',
    example: SplitTypeDto.EQUAL
  })
  @IsEnum(SplitTypeDto)
  kind: SplitTypeDto;

  @ApiPropertyOptional({
    type: [String],
    description: 'Danh sách group_member_id tham gia chia (cho EQUAL)',
    example: ['member-uuid-1', 'member-uuid-2']
  })
  @IsOptional()
  @IsArray()
  @ArrayNotEmpty()
  @IsUUID('4', { each: true })
  participants?: string[];

  @ApiPropertyOptional({
    description: 'Map group_member_id -> MoneyString (cho EXACT). Tổng phải bằng amount.',
    type: 'object',
    additionalProperties: { type: 'string' },
    example: { 'member-uuid-1': '30000', 'member-uuid-2': '70000' }
  })
  @IsOptional()
  @IsObject()
  amounts?: Record<string, string>;

  @ApiPropertyOptional({
    description: 'Map group_member_id -> percent (cho PERCENTAGE). Tổng phải bằng 100.',
    type: 'object',
    additionalProperties: { type: 'number' },
    example: { 'member-uuid-1': 30, 'member-uuid-2': 70 }
  })
  @IsOptional()
  @IsObject()
  percents?: Record<string, number>;

  @ApiPropertyOptional({
    description: 'Map group_member_id -> số suất nguyên dương (cho SHARE).',
    type: 'object',
    additionalProperties: { type: 'number' },
    example: { 'member-uuid-1': 2, 'member-uuid-2': 3 }
  })
  @IsOptional()
  @IsObject()
  shares?: Record<string, number>;
}

export class CreateExpenseDto {
  @ApiProperty({
    description: 'Tên / mô tả ngắn khoản chi',
    example: 'Ăn trưa',
    minLength: 1,
    maxLength: 200
  })
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  description: string;

  @ApiProperty({
    description: 'Tổng số tiền (MoneyString: nguyên dương, không phần thập phân)',
    example: '100000'
  })
  @IsString()
  @Validate(IsMoneyStringConstraint)
  amount: string;

  @ApiProperty({
    description: 'group_member_id của người đã trả tiền',
    example: '11111111-1111-4111-8111-111111111111'
  })
  @IsUUID('4')
  paidByMemberId: string;

  @ApiProperty({
    description: 'Thời điểm chi tiêu (ISO8601)',
    example: '2026-09-28T12:00:00Z'
  })
  @IsDateString()
  spentAt: string;

  @ApiPropertyOptional({
    description: 'UUID của danh mục khoản chi (expense_categories.id), nullable',
    example: null
  })
  @IsOptional()
  @IsUUID('4')
  category?: string | null;

  @ApiPropertyOptional({
    description: 'URL ảnh hóa đơn',
    example: 'https://example.com/receipt.jpg'
  })
  @IsOptional()
  @IsUrl({ require_protocol: true })
  receiptUrl?: string;

  @ApiProperty({
    type: CreateExpenseSplitDto,
    description: 'Cách chia khoản chi: 1 trong 4 kiểu'
  })
  @IsObject()
  @ValidateNested()
  @Type(() => CreateExpenseSplitDto)
  @Validate(IsValidSplitConstraint)
  split: CreateExpenseSplitDto;
}

export class UpdateExpenseSplitDto extends CreateExpenseSplitDto {}

export class UpdateExpenseDto {
  @ApiPropertyOptional({
    description: 'Tên / mô tả ngắn khoản chi',
    example: 'Ăn trưa 2 người',
    minLength: 1,
    maxLength: 200
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  description?: string;

  @ApiPropertyOptional({
    description: 'Tổng số tiền (MoneyString)',
    example: '120000'
  })
  @IsOptional()
  @IsString()
  @Validate(IsMoneyStringConstraint)
  amount?: string;

  @ApiPropertyOptional({
    description: 'group_member_id của người đã trả tiền',
    example: '11111111-1111-4111-8111-111111111111'
  })
  @IsOptional()
  @IsUUID('4')
  paidByMemberId?: string;

  @ApiPropertyOptional({
    description: 'Thời điểm chi tiêu (ISO8601)',
    example: '2026-09-28T12:00:00Z'
  })
  @IsOptional()
  @IsDateString()
  spentAt?: string;

  @ApiPropertyOptional({
    description: 'UUID của danh mục khoản chi, có thể là null để bỏ danh mục',
    example: null
  })
  @IsOptional()
  @IsUUID('4')
  category?: string | null;

  @ApiPropertyOptional({
    description: 'URL ảnh hóa đơn',
    example: 'https://example.com/receipt.jpg'
  })
  @IsOptional()
  @IsUrl({ require_protocol: true })
  receiptUrl?: string;

  @ApiPropertyOptional({
    type: UpdateExpenseSplitDto,
    description: 'Cách chia khoản chi — nếu được cung cấp thì shares sẽ được tính lại toàn bộ'
  })
  @IsOptional()
  @IsObject()
  @ValidateNested()
  @Type(() => UpdateExpenseSplitDto)
  @Validate(IsValidSplitConstraint)
  split?: UpdateExpenseSplitDto;

  @ApiProperty({
    description: 'Version hiện tại của khoản chi (khóa lạc quan). PATCH phải kèm version đúng.',
    example: 1
  })
  @IsInt()
  @Min(1)
  version: number;
}

export class CreateAdjustmentDto {
  @ApiProperty({
    description: 'Độ thay đổi của khoản chi gốc (MoneyString, cho phép âm để giảm, dương để tăng). Không được là 0.',
    example: '-15000'
  })
  @IsString()
  @Matches(/^(0|-?[1-9]\d*)$/, {
    message: 'delta must be a valid integer MoneyString (allow negative, no leading zeros except "0")'
  })
  delta: string;

  @ApiProperty({
    description: 'Lý do điều chỉnh',
    example: 'Sai giá tiền, sửa lại cho đúng',
    minLength: 1,
    maxLength: 500
  })
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(500)
  reason: string;
}

export class ExpenseShareResponseDto {
  @ApiProperty()
  groupMemberId: string;

  @ApiProperty({ description: 'Số tiền phần chia (MoneyString)' })
  amount: string;
}

export class ExpenseAdjustmentInfoDto {
  @ApiProperty({ description: 'ID của khoản chi gốc mà khoản chi này điều chỉnh (nếu là adjustment)' })
  adjustsExpenseId: string | null;

  @ApiProperty({ description: 'Lý do điều chỉnh (nếu là adjustment)' })
  reason: string | null;
}

export class ExpenseResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  groupId: string;

  @ApiProperty()
  description: string;

  @ApiProperty({ description: 'Tổng số tiền (MoneyString)' })
  amount: string;

  @ApiProperty()
  paidByMemberId: string;

  @ApiProperty()
  createdByUserId: string;

  @ApiProperty()
  spentAt: Date;

  @ApiProperty({ nullable: true })
  categoryId: string | null;

  @ApiProperty({ nullable: true })
  receiptUrl: string | null;

  @ApiProperty({ enum: ['ACTIVE', 'LOCKED', 'DELETED'] })
  status: 'ACTIVE' | 'LOCKED' | 'DELETED';

  @ApiProperty({ enum: SplitTypeDto })
  splitType: SplitTypeDto;

  @ApiProperty({ description: 'Version hiện tại (cho khóa lạc quan)' })
  version: number;

  @ApiProperty({ type: [ExpenseShareResponseDto] })
  shares: ExpenseShareResponseDto[];

  @ApiProperty({ type: ExpenseAdjustmentInfoDto })
  adjustment: ExpenseAdjustmentInfoDto;

  @ApiProperty({
    description:
      'Danh sách các khoản chi điều chỉnh liên quan đến khoản chi gốc này (chỉ trả về khi GET /expenses/:id)',
    type: () => [Object],
    required: false
  })
  adjustments?: unknown[];

  @ApiProperty()
  createdAt: Date;

  @ApiProperty()
  updatedAt: Date;
}

export class ExpenseListPageDto {
  @ApiProperty({ type: [ExpenseResponseDto] })
  items: ExpenseResponseDto[];

  @ApiProperty({
    description: 'Con trỏ cho trang kế tiếp (null = hết)',
    nullable: true,
    example: 'NEXT_CURSOR_STRING'
  })
  nextCursor: string | null;
}
