import { ApiProperty } from '@nestjs/swagger';
import { IsNotEmpty, IsString } from 'class-validator';

export class SignOutDto {
  @ApiProperty({ description: 'Refresh token cần thu hồi' })
  @IsString()
  @IsNotEmpty()
  refreshToken: string;
}
