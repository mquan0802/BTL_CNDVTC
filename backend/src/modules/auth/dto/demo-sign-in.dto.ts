import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsEmail, IsNotEmpty, IsString } from 'class-validator';

/** Đường đăng nhập demo — chỉ dành cho tài khoản seed sẵn (Mục 7.1). */
export class DemoSignInDto {
  @ApiProperty({ example: 'dtu0707@gmail.com' })
  // Email seed đều viết thường (user.seed.ts) — chuẩn hoá để gõ hoa/thừa dấu cách vẫn đăng nhập được.
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim().toLowerCase() : value))
  @IsEmail()
  @IsNotEmpty()
  email: string;

  @ApiProperty({ example: 'nguyenthiduyen' })
  @IsString()
  @IsNotEmpty()
  password: string;
}
