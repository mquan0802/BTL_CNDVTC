import { ApiProperty } from '@nestjs/swagger';

export class PublicUserResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;
}

export class OwnProfileResponseDto extends PublicUserResponseDto {
  @ApiProperty()
  email: string;

  @ApiProperty({ enum: ['ACTIVE', 'LOCKED'] })
  status: 'ACTIVE' | 'LOCKED';

  @ApiProperty({ description: 'Chỉ dùng để ẩn/hiện giao diện quản trị; quyền thật do AdminGuard kiểm tra' })
  isAdmin: boolean;

  @ApiProperty()
  createdAt: Date;

  @ApiProperty()
  updatedAt: Date;
}

export class PayoutAccountResponseDto {
  @ApiProperty()
  bankCode: string;

  @ApiProperty()
  accountNumber: string;

  @ApiProperty()
  accountName: string;
}

export class BankResponseDto {
  @ApiProperty({ example: 'VCB' })
  code: string;

  @ApiProperty({ example: '970436', description: 'Mã BIN theo chuẩn VietQR của Napas' })
  bin: string;

  @ApiProperty({ example: 'Vietcombank' })
  name: string;
}
