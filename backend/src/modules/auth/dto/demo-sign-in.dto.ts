import { ApiProperty } from '@nestjs/swagger';
import { IsEmail, IsNotEmpty, IsString } from 'class-validator';

/** Đường đăng nhập demo — chỉ dành cho tài khoản seed sẵn (Mục 7.1). */
export class DemoSignInDto {
  @ApiProperty({ example: 'demo@example.com' })
  @IsEmail()
  @IsNotEmpty()
  email: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  password: string;
}
