import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { LedgerEntryType } from '../enums/ledger-entry-type.enum';

export class LedgerEntryResponseDto {
  @ApiProperty({ description: 'UUID bản ghi', example: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' })
  id: string;

  @ApiProperty({ description: 'UUID nhóm', example: '11111111-1111-4111-8111-111111111111' })
  groupId: string;

  @ApiProperty({ description: 'UUID người thực hiện hành động', example: '22222222-2222-4222-8222-222222222222' })
  actorId: string;

  @ApiProperty({ enum: LedgerEntryType, description: 'Loại sự kiện' })
  type: LedgerEntryType;

  @ApiPropertyOptional({
    description: 'Dữ liệu bổ sung',
    type: 'object',
    additionalProperties: true,
    nullable: true
  })
  meta: Record<string, unknown> | null;

  @ApiProperty({ description: 'Thời điểm tạo bản ghi (UTC)' })
  createdAt: Date;
}

export class LedgerPageResponseDto {
  @ApiProperty({ type: [LedgerEntryResponseDto] })
  items: LedgerEntryResponseDto[];

  @ApiProperty({ description: 'Tổng số bản ghi của nhóm', example: 42 })
  total: number;

  @ApiProperty({ description: 'Số bản ghi mỗi trang', example: 20 })
  limit: number;

  @ApiProperty({ description: 'Số bản ghi đã bỏ qua', example: 0 })
  offset: number;
}
