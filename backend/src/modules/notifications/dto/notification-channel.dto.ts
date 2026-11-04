import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsInt, IsOptional, IsString, Length, Matches, Min } from 'class-validator';

export class CreateNotificationChannelDto {
  @ApiProperty({ example: 'EMAIL', description: 'Phải khớp một adapter đã đăng ký trong mã nguồn' })
  @IsString()
  @Matches(/^[A-Z][A-Z0-9_]{1,29}$/, { message: 'key chỉ gồm chữ HOA, số, gạch dưới; 2-30 ký tự' })
  key: string;

  @ApiProperty({ example: 'Email' })
  @IsString()
  @Length(1, 100)
  label: string;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional({ default: 0 })
  @IsOptional()
  @IsInt()
  @Min(0)
  sortOrder?: number;
}

/** `key` không đổi được sau khi tạo — nó là khoá ngoại của delivery và cài đặt. */
export class UpdateNotificationChannelDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 100)
  label?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(0)
  sortOrder?: number;
}

export class NotificationChannelResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  key: string;

  @ApiProperty()
  label: string;

  @ApiProperty()
  enabled: boolean;

  @ApiProperty()
  sortOrder: number;
}
