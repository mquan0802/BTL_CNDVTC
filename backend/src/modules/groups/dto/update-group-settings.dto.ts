import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsOptional } from 'class-validator';

export class UpdateGroupSettingsDto {
  @ApiPropertyOptional({
    enum: ['REQUIRED', 'AUTO'],
    description:
      'REQUIRED = trưởng nhóm duyệt yêu cầu vào nhóm, AUTO = tự động thêm — áp dụng chung cho deep link và QR'
  })
  @IsOptional()
  @IsIn(['REQUIRED', 'AUTO'])
  joinApproval?: 'REQUIRED' | 'AUTO';
}
