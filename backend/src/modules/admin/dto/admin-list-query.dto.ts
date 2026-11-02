import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsOptional, IsString, MaxLength } from 'class-validator';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';

export class AdminListQueryDto extends CursorPaginationQueryDto {
  @ApiPropertyOptional({
    description: 'Từ khóa — không phân biệt dấu và hoa thường. Người dùng: tên hoặc email; nhóm: tên nhóm',
    example: 'tú'
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MaxLength(100)
  q?: string;
}
