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
}

export class GroupDetailResponseDto extends GroupSummaryResponseDto {
  @ApiProperty({ type: [GroupMemberResponseDto] })
  members: GroupMemberResponseDto[];
}
