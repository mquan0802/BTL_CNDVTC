import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, Max, Min } from 'class-validator';

/**
 * Trường phân trang chung cho mọi endpoint danh sách — kế thừa lớp này
 * (hoặc `CursorPaginationQueryDto`/`PageNumberPaginationQueryDto` bên dưới)
 * thay vì tự khai lại `limit` mỗi lần thêm endpoint mới.
 */
export class PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Số bản ghi mỗi trang (1-100, mặc định 20)', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  limit?: number = 20;
}

/** Phân trang kiểu con trỏ (cursor) — dùng cho danh sách sắp mới nhất trước, dữ liệu liên tục thêm. */
export class CursorPaginationQueryDto extends PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Con trỏ từ `nextCursor` của trang trước' })
  @IsOptional()
  @IsString()
  cursor?: string;
}

/**
 * Phân trang kiểu số trang (VD `page=5`) — chưa có endpoint nào dùng, thêm sẵn
 * để sau này kế thừa được ngay. `offset` quy đổi sẵn từ `page`, tầng service
 * chỉ cần dùng `.offset` mà không phải tự tính `(page - 1) * limit`.
 */
export class PageNumberPaginationQueryDto extends PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Trang hiện tại (bắt đầu từ 1, mặc định 1)', example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number = 1;

  get offset(): number {
    return ((this.page ?? 1) - 1) * (this.limit ?? 20);
  }
}
