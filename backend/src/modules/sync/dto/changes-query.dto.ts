import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, Max, Min } from 'class-validator';

export class ChangesQueryDto {
  @ApiPropertyOptional({ description: 'revision đã lưu ở thiết bị; 0 = tải toàn bộ', example: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  since?: number = 0;

  @ApiPropertyOptional({ description: 'Số bản ghi tối đa mỗi trang (1-500, mặc định 200)', example: 200 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(500)
  limit?: number = 200;
}
