import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsInt, IsOptional, Min } from 'class-validator';
import { Type } from 'class-transformer';

import { PaginationQueryDto } from 'src/common/dto/pagination-query.dto';

export class GetLedgerQueryDto extends PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Số bản ghi bỏ qua (mặc định 0)', example: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  offset?: number = 0;
}
