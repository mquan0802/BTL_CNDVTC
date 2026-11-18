import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsUUID, Max, Min } from 'class-validator';

export class FriendDebtSummaryQueryDto {
  @ApiPropertyOptional({ description: 'Số kết quả mỗi trang (1-100, mặc định 20)', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  limit = 20;

  @ApiPropertyOptional({ description: 'friendId cuối cùng đã đọc ở trang trước' })
  @IsOptional()
  @IsUUID('4')
  cursor?: string;
}

export class SharedDebtGroupDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  name: string;
}

export class FriendDebtSummaryItemDto {
  @ApiProperty()
  friendId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty({ description: 'Dương: bạn nợ mình; âm: mình nợ bạn', example: '125000' })
  netAmount: string;

  @ApiProperty({ type: SharedDebtGroupDto, isArray: true })
  sharedGroups: SharedDebtGroupDto[];

  @ApiProperty({ description: 'Mình đã nhắc người này hôm nay (giờ VN) — nút "Nhắc nợ" hiện dạng đã nhắc' })
  remindedToday: boolean;
}

export class FriendDebtSummaryPageDto {
  @ApiProperty({ type: FriendDebtSummaryItemDto, isArray: true })
  items: FriendDebtSummaryItemDto[];

  @ApiProperty({ nullable: true })
  nextCursor: string | null;
}
