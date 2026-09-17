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
