import { ApiProperty } from '@nestjs/swagger';

/** Không trả thông tin tài khoản ngân hàng — màn quản trị không cần và không nên thấy. */
export class AdminUserDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ example: 'dtu0707@gmail.com' })
  email: string;

  @ApiProperty({ example: 'dtu0707' })
  username: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty({ enum: ['ACTIVE', 'LOCKED'] })
  status: 'ACTIVE' | 'LOCKED';

  @ApiProperty({ description: 'Email nằm trong ADMIN_EMAILS — tài khoản này không khóa được' })
  isAdmin: boolean;

  @ApiProperty()
  createdAt: Date;
}

export class AdminUserPageDto {
  @ApiProperty({ type: [AdminUserDto] })
  items: AdminUserDto[];

  @ApiProperty({ description: 'Con trỏ cho trang kế tiếp (null = hết)', nullable: true })
  nextCursor: string | null;
}
