import { ApiProperty } from '@nestjs/swagger';
import { ArrayMaxSize, ArrayMinSize, ArrayUnique, IsArray, IsUUID } from 'class-validator';

export class OpenHiddenGroupDto {
  @ApiProperty({ type: [String], description: 'user_id các bạn cùng ghi khoản (1–20 người, không gồm chính mình)' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(20)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  memberUserIds: string[];
}

export class OpenHiddenGroupResponseDto {
  @ApiProperty()
  groupId: string;
}

export class HiddenGroupRefDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ description: 'Tên các thành viên lúc tạo' })
  name: string;

  @ApiProperty()
  memberCount: number;
}

export class FriendDebtResponseDto {
  @ApiProperty()
  friendId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({
    description: 'MoneyString có dấu. Dương: bạn nợ mình; âm: mình nợ bạn; "0": cân bằng',
    example: '150000'
  })
  netAmount: string;

  @ApiProperty({ type: [HiddenGroupRefDto] })
  groups: HiddenGroupRefDto[];
}
