import { ApiProperty } from '@nestjs/swagger';

export class ShareChangeDto {
  @ApiProperty()
  groupMemberId: string;

  @ApiProperty({ description: 'MoneyString' })
  amount: string;
}

export class ApprovalChangeDto {
  @ApiProperty()
  memberId: string;

  @ApiProperty({ enum: ['PENDING', 'APPROVED', 'REJECTED'] })
  decision: 'PENDING' | 'APPROVED' | 'REJECTED';

  @ApiProperty({ nullable: true, description: 'Lý do không đồng thuận' })
  reason: string | null;

  @ApiProperty({ nullable: true, description: 'ISO8601' })
  decidedAt: string | null;
}

export class ExpenseChangeDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  title: string;

  @ApiProperty({ nullable: true })
  description: string | null;

  @ApiProperty({ description: 'MoneyString' })
  amount: string;

  @ApiProperty()
  paidByMemberId: string;

  @ApiProperty()
  createdByUserId: string;

  @ApiProperty({ description: 'ISO8601' })
  spentAt: string;

  @ApiProperty({ enum: ['ACTIVE', 'LOCKED', 'DELETED', 'PENDING_APPROVAL', 'REJECTED'] })
  status: 'ACTIVE' | 'LOCKED' | 'DELETED' | 'PENDING_APPROVAL' | 'REJECTED';

  @ApiProperty({ type: [ShareChangeDto] })
  shares: ShareChangeDto[];

  @ApiProperty({ type: [ApprovalChangeDto], description: 'Rỗng với khoản chi tạo trước khi có tính năng đồng thuận' })
  approvals: ApprovalChangeDto[];

  @ApiProperty({ description: 'Version cho khóa lạc quan — gửi kèm khi sửa (G3-8)' })
  version: number;

  @ApiProperty({ enum: ['EQUAL', 'EXACT', 'PERCENTAGE'] })
  splitType: 'EQUAL' | 'EXACT' | 'PERCENTAGE';

  @ApiProperty({ nullable: true })
  receiptUrl: string | null;

  @ApiProperty({ nullable: true, description: 'Danh mục của nhóm (expense_categories.id), không bắt buộc' })
  categoryId: string | null;

  @ApiProperty({ description: 'ISO8601 — dùng cho quy tắc "bên sửa sau thắng" (G3-8)' })
  updatedAt: string;

  @ApiProperty()
  revision: number;
}

export class SettlementChangeDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  payerMemberId: string;

  @ApiProperty()
  payeeMemberId: string;

  @ApiProperty({ description: 'MoneyString' })
  amount: string;

  @ApiProperty({ enum: ['PENDING', 'AWAITING_CONFIRMATION', 'COMPLETED', 'REJECTED', 'CANCELLED'] })
  status: 'PENDING' | 'AWAITING_CONFIRMATION' | 'COMPLETED' | 'REJECTED' | 'CANCELLED';

  @ApiProperty({ nullable: true, description: 'ISO8601' })
  confirmedAt: string | null;

  @ApiProperty()
  revision: number;
}

export class ChangesResponseDto {
  @ApiProperty({ type: [ExpenseChangeDto], description: 'Gồm cả khoản chi DELETED để thiết bị xóa khỏi kho' })
  expenses: ExpenseChangeDto[];

  @ApiProperty({ type: [SettlementChangeDto] })
  settlements: SettlementChangeDto[];

  @ApiProperty({ description: 'Lưu làm `since` cho lần gọi sau' })
  revision: number;

  @ApiProperty({ description: 'true = còn trang tiếp, gọi lại ngay với since = revision' })
  hasMore: boolean;
}
