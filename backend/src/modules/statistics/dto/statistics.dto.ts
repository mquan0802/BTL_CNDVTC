import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsDateString, IsEnum, IsOptional } from 'class-validator';

export enum StatisticsGranularity {
  DAY = 'day',
  WEEK = 'week',
  MONTH = 'month'
}

export class StatisticsQueryDto {
  @ApiPropertyOptional({ description: 'Thời điểm bắt đầu (ISO 8601)', format: 'date-time' })
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ description: 'Thời điểm kết thúc (ISO 8601)', format: 'date-time' })
  @IsOptional()
  @IsDateString()
  to?: string;
}

export class TimelineStatisticsQueryDto extends StatisticsQueryDto {
  @ApiPropertyOptional({ enum: StatisticsGranularity, default: StatisticsGranularity.DAY })
  @IsOptional()
  @IsEnum(StatisticsGranularity)
  granularity: StatisticsGranularity = StatisticsGranularity.DAY;
}

export class GroupStatisticsSummaryDto {
  @ApiProperty({ description: 'MoneyString', example: '125000' })
  totalSpent: string;

  @ApiProperty({ example: 4 })
  expenseCount: number;

  @ApiProperty({ description: 'MoneyString, chia nguyên theo đơn vị tiền tệ', example: '31250' })
  averagePerExpense: string;

  @ApiProperty({ example: 3 })
  memberCount: number;
}

export class CategoryStatisticsDto {
  @ApiProperty({ nullable: true, description: 'Tên danh mục; null nếu khoản chi chưa được phân loại' })
  category: string | null;

  @ApiProperty({ description: 'MoneyString', example: '125000' })
  totalAmount: string;

  @ApiProperty({ example: 4 })
  expenseCount: number;

  @ApiProperty({ description: 'Tỷ lệ phần trăm trên tổng chi tiêu', example: 25 })
  percentage: number;
}

export class TimelineStatisticsDto {
  @ApiProperty({ description: 'Ngày, ngày đầu tuần hoặc tháng theo giờ Việt Nam', example: '2026-10-01' })
  period: string;

  @ApiProperty({ description: 'MoneyString', example: '125000' })
  totalAmount: string;

  @ApiProperty({ example: 4 })
  expenseCount: number;
}

export class StatisticsUserDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;
}

export class MemberStatisticsDto {
  @ApiProperty()
  memberId: string;

  @ApiProperty({ type: StatisticsUserDto })
  user: StatisticsUserDto;

  @ApiProperty({ description: 'MoneyString', example: '125000' })
  totalPaid: string;

  @ApiProperty({ description: 'MoneyString', example: '62500' })
  totalOwed: string;
}

export class PersonalGroupStatisticsDto {
  @ApiProperty()
  groupId: string;

  @ApiProperty()
  name: string;

  @ApiProperty({ description: 'MoneyString', example: '62500' })
  totalOwed: string;
}

export class PersonalStatisticsDto {
  @ApiProperty({ description: 'MoneyString', example: '62500' })
  totalSpentAcrossGroups: string;

  @ApiProperty({ type: [PersonalGroupStatisticsDto] })
  byGroup: PersonalGroupStatisticsDto[];
}
