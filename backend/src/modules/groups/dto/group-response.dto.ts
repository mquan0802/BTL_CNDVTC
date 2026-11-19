import { ApiProperty } from '@nestjs/swagger';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { GroupLabelResponseDto } from './group-label-response.dto';

export class GroupMemberResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  userId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty({ enum: Object.values(GroupMemberRole) })
  role: GroupMemberRole;

  @ApiProperty()
  joinedAt: Date;
}

export class GroupSummaryResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  name: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty({ enum: ['ACTIVE', 'ARCHIVED'] })
  status: 'ACTIVE' | 'ARCHIVED';

  @ApiProperty({ enum: Object.values(GroupMemberRole) })
  myRole: GroupMemberRole;

  @ApiProperty({
    enum: ['REQUIRED', 'AUTO'],
    description:
      'REQUIRED = trưởng nhóm duyệt yêu cầu vào nhóm, AUTO = tự động thêm — áp dụng chung cho deep link và QR'
  })
  joinApproval: 'REQUIRED' | 'AUTO';

  @ApiProperty({ type: [GroupLabelResponseDto] })
  labels: GroupLabelResponseDto[];
}

export class MyGroupSummaryResponseDto extends GroupSummaryResponseDto {
  @ApiProperty({
    type: String,
    description:
      'MoneyString có dấu. Dương = nhóm đang nợ mình (mình cần nhận), âm = mình đang nợ nhóm, "0" = cân bằng',
    example: '350000'
  })
  myBalance: string;
}

export class GroupDetailResponseDto extends GroupSummaryResponseDto {
  @ApiProperty({
    enum: ['GROUP', 'HIDDEN'],
    description: 'HIDDEN = nhóm ẩn của tab "Chi riêng": ẩn mọi thao tác quản trị'
  })
  kind: 'GROUP' | 'HIDDEN';

  @ApiProperty({ type: [GroupMemberResponseDto] })
  members: GroupMemberResponseDto[];
}

export class GroupSettingsResponseDto {
  @ApiProperty({
    enum: ['REQUIRED', 'AUTO'],
    description:
      'REQUIRED = trưởng nhóm duyệt yêu cầu vào nhóm, AUTO = tự động thêm — áp dụng chung cho deep link và QR'
  })
  joinApproval: 'REQUIRED' | 'AUTO';
}
