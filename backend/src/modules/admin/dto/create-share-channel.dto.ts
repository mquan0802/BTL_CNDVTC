import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsIn, IsInt, IsOptional, IsString, IsUrl, Matches, MaxLength, MinLength } from 'class-validator';
import { SHARE_CHANNEL_LAUNCH_TYPES, ShareChannelLaunchType } from '../entities/share-channel.entity';

export class CreateShareChannelDto {
  @ApiProperty({ example: 'telegram', description: 'Mã duy nhất, không sửa được sau khi tạo' })
  @Matches(/^[a-z0-9_]{2,30}$/)
  key: string;

  @ApiProperty({ example: 'Telegram' })
  @IsString()
  @MinLength(1)
  @MaxLength(100)
  label: string;

  @ApiPropertyOptional({ example: 'https://example.com/telegram.png', nullable: true })
  @IsOptional()
  @IsUrl({ protocols: ['https'], require_protocol: true })
  iconUrl?: string | null;

  @ApiProperty({ enum: SHARE_CHANNEL_LAUNCH_TYPES })
  @IsIn(SHARE_CHANNEL_LAUNCH_TYPES)
  launchType: ShareChannelLaunchType;

  @ApiPropertyOptional({ example: 'https://t.me/share/url?url={link}', nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  urlTemplate?: string | null;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional({ default: 0 })
  @IsOptional()
  @IsInt()
  sortOrder?: number;
}
