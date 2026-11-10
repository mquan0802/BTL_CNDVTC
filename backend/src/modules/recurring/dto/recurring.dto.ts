import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsEnum,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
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
import { RecurringFrequency } from '../entities/recurring-rule.entity';

export const RECURRING_FREQUENCIES: RecurringFrequency[] = ['DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'];

export class CreateRecurringRuleDto {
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

  @ApiProperty({ description: 'UUID thành viên được ghi nhận là người trả' })
  @IsUUID('4')
  paidByMemberId: string;

  @ApiProperty({ type: CreateExpenseSplitDto })
  @IsObject()
  @ValidateNested()
  @Type(() => CreateExpenseSplitDto)
  @Validate(IsValidSplitConstraint)
  defaultSplit: CreateExpenseSplitDto;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  requiresConfirmation?: boolean = true;

  @ApiProperty({ format: 'date-time', description: 'Lần chạy đầu tiên; phải có múi giờ ISO 8601' })
  @IsDateString()
  nextRunAt: string;
}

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

  @ApiProperty()
  paidByMemberId: string;

  @ApiProperty()
  requiresConfirmation: boolean;

  @ApiProperty()
  isActive: boolean;

  @ApiProperty()
  nextRunAt: Date;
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
