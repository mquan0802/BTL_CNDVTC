import { ApiProperty } from '@nestjs/swagger';
import { IsNotEmpty, IsString } from 'class-validator';

export class GoogleSignInDto {
  @ApiProperty({ description: 'Google ID Token lấy từ Google Sign-In SDK trên mobile' })
  @IsString()
  @IsNotEmpty()
  idToken: string;
}
