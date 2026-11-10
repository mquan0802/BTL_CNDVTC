import { ApiProperty, ApiPropertyOptional, OmitType, PartialType } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsEnum,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  MaxLength,
  MinLength,
  Validate,
  ValidateNested
} from 'class-validator';
import {
  CreateExpenseSplitDto,
  IsMoneyStringConstraint,
  IsValidSplitConstraint
} from 'src/modules/expenses/dto/expense.dto';
import { RecurringFrequency, RecurringRuleKind } from '../entities/recurring-rule.entity';

export const RECURRING_FREQUENCIES: RecurringFrequency[] = ['DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'];
export const RECURRING_KINDS: RecurringRuleKind[] = ['EXPENSE', 'DEBT_REMINDER'];

export class CreateRecurringRuleDto {
  @ApiPropertyOptional({ enum: RECURRING_KINDS, default: 'EXPENSE' })
  @IsOptional()
  @IsEnum(RECURRING_KINDS)
  kind?: RecurringRuleKind;

  @ApiProperty({ example: 'Tiền điện' })
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  title: string;

  @ApiPropertyOptional({ description: 'UUID danh mục chi tiêu' })
  @IsOptional()
  @IsUUID('4')
  category?: string | null;

  @ApiProperty({ enum: RECURRING_FREQUENCIES, example: 'MONTHLY' })
  @IsEnum(RECURRING_FREQUENCIES)
  cadence: RecurringFrequency;

  @ApiPropertyOptional({ description: 'MoneyString; bắt buộc khi requiresConfirmation=false', example: '500000' })
  @IsOptional()
  @IsString()
  @Validate(IsMoneyStringConstraint)
  amount?: string;

  @ApiPropertyOptional({ description: 'UUID thành viên phụ trách — bắt buộc khi kind = EXPENSE' })
  @IsOptional()
  @IsUUID('4')
  paidByMemberId?: string;

  @ApiPropertyOptional({ type: CreateExpenseSplitDto, description: 'Bắt buộc khi kind = EXPENSE' })
  @IsOptional()
  @IsObject()
  @ValidateNested()
  @Type(() => CreateExpenseSplitDto)
  @Validate(IsValidSplitConstraint)
  defaultSplit?: CreateExpenseSplitDto;

  // KHÔNG gán `= true` ở đây: PartialType chép cả giá trị khởi tạo sang UpdateRecurringRuleDto, làm PATCH nào
  // cũng âm thầm bật lại chế độ cần xác nhận. Mặc định true đặt trong service.
  @ApiPropertyOptional({ description: 'Mặc định true; chỉ dùng khi kind = EXPENSE' })
  @IsOptional()
  @IsBoolean()
  requiresConfirmation?: boolean;

  @ApiProperty({ format: 'date-time', description: 'Lần chạy đầu tiên; phải có múi giờ ISO 8601' })
  @IsDateString()
  nextRunAt: string;

  @ApiPropertyOptional({
    example: '2027-06-30',
    nullable: true,
    description: 'Ngày kết thúc theo giờ VN, có tính. Bỏ trống/null = chạy mãi'
  })
  @IsOptional()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'endsOn phải có dạng YYYY-MM-DD' })
  @IsDateString({ strict: true })
  endsOn?: string | null;
}

export class UpdateRecurringRuleDto extends PartialType(OmitType(CreateRecurringRuleDto, ['kind'] as const)) {}

export class ConfirmRecurringRunDto {
  @ApiProperty({ description: 'Số tiền thực tế (MoneyString)', example: '523400' })
  @IsString()
  @Validate(IsMoneyStringConstraint)
  amount: string;
}

export class RecurringRuleResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  groupId: string;

  @ApiProperty({ enum: RECURRING_KINDS })
  kind: RecurringRuleKind;

  @ApiProperty()
  title: string;

  @ApiProperty({ nullable: true })
  categoryId: string | null;

  @ApiProperty({ enum: RECURRING_FREQUENCIES })
  cadence: RecurringFrequency;

  @ApiProperty({ nullable: true, description: 'MoneyString' })
  amount: string | null;

  @ApiProperty({ type: CreateExpenseSplitDto, nullable: true })
  defaultSplit: CreateExpenseSplitDto | null;

  @ApiProperty({ nullable: true })
  paidByMemberId: string | null;

  @ApiProperty()
  requiresConfirmation: boolean;

  @ApiProperty()
  isActive: boolean;

  @ApiProperty()
  nextRunAt: Date;

  @ApiProperty({ nullable: true, example: '2027-06-30' })
  endsOn: string | null;

  @ApiProperty({ nullable: true })
  pausedAt: Date | null;

  @ApiProperty({ nullable: true, description: 'Lý do hệ thống tự tạm dừng; null nếu chủ nhóm tự dừng' })
  pauseReason: string | null;
}

export class PendingRecurringRunResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  ruleId: string;

  @ApiProperty()
  groupId: string;

  @ApiProperty()
  title: string;

  @ApiProperty()
  periodKey: string;

  @ApiProperty()
  scheduledFor: Date;

  @ApiProperty({ nullable: true, description: 'Số tiền của quy tắc (MoneyString) — số gợi ý khi nhập số thực tế' })
  amount: string | null;

  @ApiProperty({ enum: ['PENDING'] })
  status: 'PENDING';
}

export class RecurringRunResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  ruleId: string;

  @ApiProperty()
  periodKey: string;

  @ApiProperty()
  scheduledFor: Date;

  @ApiProperty({ enum: ['PENDING', 'COMPLETED', 'SKIPPED'] })
  status: 'PENDING' | 'COMPLETED' | 'SKIPPED';

  @ApiProperty({ nullable: true })
  expenseId: string | null;
}
