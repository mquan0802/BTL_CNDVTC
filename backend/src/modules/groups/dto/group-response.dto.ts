import { ApiProperty } from '@nestjs/swagger';

export class GroupMemberResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  userId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty({ enum: ['OWNER', 'MEMBER'] })
  role: 'OWNER' | 'MEMBER';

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

  @ApiProperty({ enum: ['OWNER', 'MEMBER'] })
  myRole: 'OWNER' | 'MEMBER';

  @ApiProperty({
    enum: ['REQUIRED', 'AUTO'],
    description:
      'REQUIRED = trưởng nhóm duyệt yêu cầu vào nhóm, AUTO = tự động thêm — áp dụng chung cho deep link và QR'
  })
  joinApproval: 'REQUIRED' | 'AUTO';
}

export class GroupDetailResponseDto extends GroupSummaryResponseDto {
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
