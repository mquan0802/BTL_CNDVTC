import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsNotEmpty, IsString, MaxLength } from 'class-validator';

export class UpsertPayoutAccountDto {
  @ApiProperty({ example: 'VCB', maxLength: 20 })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim().toUpperCase() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(20)
  bankCode: string;

  @ApiProperty({ example: '0123456789', minLength: 4, maxLength: 50 })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(50)
  accountNumber: string;

  @ApiProperty({ example: 'NGUYEN VAN AN', maxLength: 100 })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  accountName: string;
}
