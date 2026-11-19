import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, IsUUID, Max, Min } from 'class-validator';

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

  @ApiProperty({ enum: ['GROUP', 'HIDDEN'], description: 'HIDDEN: khoản ở tab Chi riêng' })
  kind: 'GROUP' | 'HIDDEN';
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

  @ApiProperty({ description: 'Số thanh toán người này đã báo chuyển, đang chờ mình xác nhận' })
  awaitingMyConfirmation: number;
}

export class FriendDebtSummaryPageDto {
  @ApiProperty({ type: FriendDebtSummaryItemDto, isArray: true })
  items: FriendDebtSummaryItemDto[];

  @ApiProperty({ nullable: true })
  nextCursor: string | null;
}

export class OpenSettlementDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ enum: ['PENDING', 'AWAITING_CONFIRMATION'] })
  status: 'PENDING' | 'AWAITING_CONFIRMATION';

  @ApiProperty({ example: '80000' })
  amount: string;

  @ApiProperty({ description: 'Mình là người trả' })
  payerIsMe: boolean;
}

export class FriendDebtSourceDto {
  @ApiProperty()
  groupId: string;

  @ApiProperty({ enum: ['GROUP', 'HIDDEN'] })
  kind: 'GROUP' | 'HIDDEN';

  @ApiProperty()
  name: string;

  @ApiProperty({ type: [String], description: 'Thành viên còn lại trong nhóm, trừ mình và người bạn' })
  otherMemberNames: string[];

  @ApiProperty()
  myMemberId: string;

  @ApiProperty()
  friendMemberId: string;

  @ApiProperty({ description: 'Có dấu, khác 0. Dương: bạn nợ mình trong nhóm này', example: '80000' })
  amount: string;

  @ApiProperty({ type: OpenSettlementDto, nullable: true })
  openSettlement: OpenSettlementDto | null;
}

export class FriendDebtDetailDto {
  @ApiProperty()
  friendId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'Tổng các amount trong sources', example: '30000' })
  netAmount: string;

  @ApiProperty()
  remindedToday: boolean;

  @ApiProperty({ type: FriendDebtSourceDto, isArray: true })
  sources: FriendDebtSourceDto[];
}

export class FriendPaymentsQueryDto {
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
}

export class FriendPaymentDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  groupId: string;

  @ApiProperty({ enum: ['GROUP', 'HIDDEN'], description: 'HIDDEN: khoản Chi riêng' })
  kind: 'GROUP' | 'HIDDEN';

  @ApiProperty()
  groupName: string;

  @ApiProperty({ description: 'Lúc hoàn tất' })
  occurredAt: string;

  @ApiProperty({ description: 'Số tiền thực nhận nếu có', example: '150000' })
  amount: string;

  @ApiProperty({ description: 'true: mình trả người kia; false: người kia trả mình' })
  paidByMe: boolean;

  @ApiProperty()
  counterpartUserId: string;

  @ApiProperty()
  counterpartName: string;
}

export class FriendPaymentPageDto {
  @ApiProperty({ type: FriendPaymentDto, isArray: true })
  items: FriendPaymentDto[];

  @ApiProperty({ nullable: true, type: String })
  nextCursor: string | null;
}
