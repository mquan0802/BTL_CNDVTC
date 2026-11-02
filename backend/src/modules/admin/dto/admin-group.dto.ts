import { ApiProperty } from '@nestjs/swagger';

export class AdminGroupDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ example: 'Đà Lạt 2026' })
  name: string;

  @ApiProperty({ enum: ['ACTIVE', 'ARCHIVED'] })
  status: 'ACTIVE' | 'ARCHIVED';

  @ApiProperty({ example: 'VND' })
  currencyCode: string;

  @ApiProperty({ description: 'Id người tạo nhóm' })
  createdBy: string;

  @ApiProperty({ description: 'Số thành viên hiện còn trong nhóm (chưa rời)', example: 4 })
  memberCount: number;

  @ApiProperty()
  createdAt: Date;
}

export class AdminGroupPageDto {
  @ApiProperty({ type: [AdminGroupDto] })
  items: AdminGroupDto[];

  @ApiProperty({ description: 'Con trỏ cho trang kế tiếp (null = hết)', nullable: true })
  nextCursor: string | null;
}
