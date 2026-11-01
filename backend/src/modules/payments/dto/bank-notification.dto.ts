import { ApiProperty } from '@nestjs/swagger';
import { IsInt, IsString, Length, Min } from 'class-validator';

/** Đúng ba trường Kotlin gửi (spec Mục 4.2). ValidationPipe (`forbidNonWhitelisted`) trả 400 nếu thừa. */
export class BankNotificationDto {
  @ApiProperty({ example: 'com.mbmobile' })
  @IsString()
  @Length(1, 100)
  pkg: string;

  @ApiProperty({ example: 'TK 0123456789|GD: +2,000VND 16/10/26 14:32|SD: 5,230,000VND|ND: BTL7K3M4X ...' })
  @IsString()
  @Length(1, 4000)
  rawText: string;

  @ApiProperty({
    example: 1760600000000,
    description: 'Lúc ngân hàng báo (epoch mili-giây). Dữ liệu nghiệp vụ — KHÔNG so với ngưỡng 5 phút'
  })
  @IsInt()
  @Min(0)
  postedAt: number;
}
