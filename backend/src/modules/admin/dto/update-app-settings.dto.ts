import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsIn, IsOptional, IsString, IsUrl, MaxLength, MinLength, ValidateIf } from 'class-validator';
import { APP_PRIMARY_COLORS } from '../app-colors';

/** Mọi trường tùy chọn. Chỉ `logoUrl` nhận `null` (gỡ logo); hai trường kia gửi `null` là 400 vì cột not null. */
export class UpdateAppSettingsDto {
  @ApiPropertyOptional({ example: 'Quản lý chi tiêu nhóm' })
  @ValidateIf((o: UpdateAppSettingsDto) => o.appName !== undefined)
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(50)
  appName?: string;

  @ApiPropertyOptional({ example: 'https://res.cloudinary.com/demo/logo.png', nullable: true })
  @IsOptional()
  @IsUrl({ protocols: ['https'], require_protocol: true })
  logoUrl?: string | null;

  @ApiPropertyOptional({ enum: APP_PRIMARY_COLORS })
  @ValidateIf((o: UpdateAppSettingsDto) => o.primaryColor !== undefined)
  @IsIn(APP_PRIMARY_COLORS)
  primaryColor?: string;
}
