import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEnum, IsIn, IsISO8601, IsObject, IsOptional } from 'class-validator';

export enum OfflineDiscardReason {
  SUPERSEDED = 'SUPERSEDED',
  DELETED_ON_SERVER = 'DELETED_ON_SERVER',
  USER_KEPT_SERVER = 'USER_KEPT_SERVER'
}

/** Một thay đổi ngoại tuyến không được áp dụng — ghi vào nhật ký nhóm (G3-8, Mục 3.3). */
export class OfflineDiscardDto {
  @ApiProperty({ enum: ['UPDATE', 'DELETE'] })
  @IsIn(['UPDATE', 'DELETE'])
  op: 'UPDATE' | 'DELETE';

  @ApiProperty({ enum: OfflineDiscardReason })
  @IsEnum(OfflineDiscardReason)
  reason: OfflineDiscardReason;

  @ApiProperty({ description: 'Thời điểm thao tác trên máy, đã hiệu chỉnh theo giờ máy chủ (ISO8601)' })
  @IsISO8601()
  clientTimestamp: string;

  @ApiPropertyOptional({ type: Object, description: 'Phần thay đổi bị bỏ (body PATCH); rỗng với DELETE' })
  @IsOptional()
  @IsObject()
  changes?: Record<string, unknown>;
}
