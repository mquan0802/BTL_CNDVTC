import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsDate } from 'class-validator';

export class CreateQrInviteDto {
  @ApiProperty({
    example: '2026-10-01T12:00:00.000Z',
    description: 'Hạn dùng mã QR — phải ở tương lai và không quá 30 ngày'
  })
  @Type(() => Date)
  @IsDate()
  expiresAt: Date;
}
