import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsString,
  Length,
  MaxLength,
  MinLength,
  ValidateNested
} from 'class-validator';
import { NOTIFICATION_TYPE_KEYS, NotificationType } from '../constants/notification-type.constant';

export class NotificationResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ example: 'EXPENSE_CREATED' })
  type: string;

  @ApiProperty()
  title: string;

  @ApiProperty()
  body: string;

  @ApiProperty({
    description: 'Tham số deep link: groupId, settlementId, expenseId…',
    type: 'object',
    additionalProperties: { type: 'string' }
  })
  data: Record<string, string>;

  @ApiProperty({ nullable: true, description: 'null = chưa đọc' })
  readAt: string | null;

  @ApiProperty()
  createdAt: string;
}

export class NotificationListResponseDto {
  @ApiProperty({ type: [NotificationResponseDto] })
  items: NotificationResponseDto[];

  @ApiPropertyOptional({ nullable: true })
  nextCursor: string | null;
}

export class NotificationPreferenceItemDto {
  @ApiProperty({ example: 'PUSH' })
  @IsString()
  channelKey: string;

  @ApiProperty({ enum: NOTIFICATION_TYPE_KEYS })
  @IsIn(NOTIFICATION_TYPE_KEYS)
  type: NotificationType;

  @ApiProperty()
  @IsBoolean()
  enabled: boolean;
}

export class UpdateNotificationSettingsDto {
  @ApiProperty({ type: [NotificationPreferenceItemDto] })
  @IsArray()
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => NotificationPreferenceItemDto)
  items: NotificationPreferenceItemDto[];
}

export class NotificationSettingsItemDto extends NotificationPreferenceItemDto {
  @ApiProperty({ description: 'true = không tắt được (DEBT_REMINDER); màn hình hiện công tắc bật và khoá' })
  mandatory: boolean;
}

export class NotificationSettingsResponseDto {
  @ApiProperty({
    type: 'array',
    items: { type: 'object', properties: { key: { type: 'string' }, label: { type: 'string' } } }
  })
  channels: { key: string; label: string }[];

  @ApiProperty({ type: [NotificationSettingsItemDto] })
  items: NotificationSettingsItemDto[];
}

export class RegisterDeviceTokenDto {
  @ApiProperty({ description: 'Token FCM của thiết bị' })
  @IsString()
  @MinLength(20)
  @MaxLength(1024)
  token: string;

  @ApiProperty({ enum: ['android', 'ios', 'web'] })
  @IsIn(['android', 'ios', 'web'])
  platform: 'android' | 'ios' | 'web';
}

export class BroadcastNotificationDto {
  @ApiProperty({ example: 'Bảo trì hệ thống' })
  @IsString()
  @Length(1, 200)
  title: string;

  @ApiProperty({ example: 'Hệ thống sẽ bảo trì lúc 2h sáng ngày mai.' })
  @IsString()
  @Length(1, 2000)
  body: string;
}
