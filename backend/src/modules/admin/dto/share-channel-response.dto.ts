import { ApiProperty } from '@nestjs/swagger';
import { SHARE_CHANNEL_LAUNCH_TYPES, ShareChannelLaunchType } from '../entities/share-channel.entity';

export class ShareChannelResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ example: 'sms' })
  key: string;

  @ApiProperty({ example: 'SMS / Tin nhắn' })
  label: string;

  @ApiProperty({ nullable: true })
  iconUrl: string | null;

  @ApiProperty({ enum: SHARE_CHANNEL_LAUNCH_TYPES })
  launchType: ShareChannelLaunchType;

  @ApiProperty({ nullable: true, example: 'sms:?body={link}' })
  urlTemplate: string | null;

  @ApiProperty()
  enabled: boolean;

  @ApiProperty()
  sortOrder: number;
}
