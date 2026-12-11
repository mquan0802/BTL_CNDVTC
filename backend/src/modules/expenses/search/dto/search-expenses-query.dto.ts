import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsArray, IsDateString, IsIn, IsOptional, IsString, IsUUID } from 'class-validator';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';

const toCsvArray = ({ value }: { value: unknown }): string[] | undefined => {
  if (typeof value !== 'string' || value.length === 0) return undefined;
  return value.split(',');
};

export class SearchExpensesQueryDto extends CursorPaginationQueryDto {
  @ApiPropertyOptional({ description: 'Từ thời điểm (ISO8601)', example: '2026-09-01T00:00:00Z' })
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ description: 'Đến thời điểm (ISO8601)', example: '2026-09-30T23:59:59Z' })
  @IsOptional()
  @IsDateString()
  to?: string;

  @ApiPropertyOptional({ description: 'Danh sách categoryId, phân tách bằng dấu phẩy' })
  @IsOptional()
  @Transform(toCsvArray)
  @IsArray()
  @IsUUID('4', { each: true })
  categories?: string[];

  @ApiPropertyOptional({ description: 'Danh sách group_member_id của người đã trả, phân tách bằng dấu phẩy' })
  @IsOptional()
  @Transform(toCsvArray)
  @IsArray()
  @IsUUID('4', { each: true })
  paidByMemberIds?: string[];

  @ApiPropertyOptional({ description: 'Danh sách group_member_id phải chịu khoản chi, phân tách bằng dấu phẩy' })
  @IsOptional()
  @Transform(toCsvArray)
  @IsArray()
  @IsUUID('4', { each: true })
  sharedByMemberIds?: string[];

  @ApiPropertyOptional({
    description: 'ACTIVE,LOCKED,PENDING_APPROVAL,REJECTED — bỏ trống nghĩa là mọi trạng thái trừ đã xoá'
  })
  @IsOptional()
  @Transform(toCsvArray)
  @IsArray()
  @IsIn(['ACTIVE', 'LOCKED', 'PENDING_APPROVAL', 'REJECTED'], { each: true })
  statuses?: ('ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED')[];

  @ApiPropertyOptional({ description: 'Từ khóa trong tiêu đề/mô tả, không phân biệt dấu và hoa thường' })
  @IsOptional()
  @IsString()
  q?: string;
}
