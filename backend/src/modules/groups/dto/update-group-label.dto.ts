import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsOptional, IsString, MaxLength, MinLength, ValidateIf } from 'class-validator';

export class UpdateGroupLabelDto {
  @ApiPropertyOptional({ example: 'Du lịch', minLength: 1, maxLength: 50 })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @MinLength(1)
  @MaxLength(50)
  title?: string;

  @ApiPropertyOptional({ example: 'flight', maxLength: 50, nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(50)
  icon?: string | null;

  @ApiPropertyOptional({ example: '#FF5733', maxLength: 20, nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(20)
  color?: string | null;
}
