import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsDate, IsOptional } from 'class-validator';

export class RotateInviteLinkDto {
  @ApiProperty({
    required: false,
    example: '2026-10-01T12:00:00.000Z',
    description: 'Hạn dùng deep link — phải ở tương lai. Không truyền = vĩnh viễn'
  })
  @IsOptional()
  @Type(() => Date)
  @IsDate()
  expiresAt?: Date;
}
