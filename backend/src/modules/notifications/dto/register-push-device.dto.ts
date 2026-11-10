import { ApiProperty } from '@nestjs/swagger';
import { IsEnum, IsString, MaxLength, MinLength } from 'class-validator';
import { PushPlatform } from '../entities/push-device.entity';

const PUSH_PLATFORMS: PushPlatform[] = ['ANDROID', 'IOS', 'WEB'];

export class RegisterPushDeviceDto {
  @ApiProperty({ description: 'FCM registration token của thiết bị' })
  @IsString()
  @MinLength(1)
  @MaxLength(1024)
  token: string;

  @ApiProperty({ enum: PUSH_PLATFORMS })
  @IsEnum(PUSH_PLATFORMS)
  platform: PushPlatform;
}
