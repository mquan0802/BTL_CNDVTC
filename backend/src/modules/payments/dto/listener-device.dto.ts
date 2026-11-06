import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsString, Length, Matches } from 'class-validator';
import { ListenerDeviceEntity } from '../entities/listener-device.entity';

export class RegisterListenerDeviceDto {
  @ApiProperty({ example: 'Samsung A54', description: 'Để người dùng nhận ra máy trong danh sách' })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @Length(1, 100)
  label: string;
}

export class RegisteredListenerDeviceDto {
  @ApiProperty({ description: 'Gửi kèm mọi sự kiện trong header X-Device-Id' })
  deviceId: string;

  @ApiProperty({
    description:
      'Chỉ trả lúc đăng ký và lúc cấp lại khoá. Máy niêm phong bằng khoá Android Keystore phía Kotlin; ' +
      'server không lưu. Khoá HMAC = byte UTF-8 của chuỗi hex này.'
  })
  deviceSecret: string;
}

/** Bằng chứng yêu cầu gắn tài khoản xuất phát từ đúng máy giữ secret (spec Mục 12.2). */
export class LinkListenerDeviceDto {
  @ApiProperty({ example: '1760600000', description: 'Epoch giây lúc máy ký — lệch tối đa 5 phút' })
  @Matches(/^\d{1,12}$/)
  timestamp: string;

  @ApiProperty({ description: 'hex(HMAC-SHA256(secret thiết bị, "<timestamp>.link:<userId của tài khoản đang gắn>"))' })
  @Matches(/^[0-9a-fA-F]{64}$/)
  signature: string;
}

export class ListenerDeviceResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() label: string;
  @ApiProperty({ type: String, format: 'date-time' }) createdAt: Date;
  @ApiProperty({ type: String, format: 'date-time', nullable: true }) lastUsedAt: Date | null;
  @ApiProperty({ type: String, format: 'date-time', nullable: true }) revokedAt: Date | null;
}

export function toListenerDeviceResponse(d: ListenerDeviceEntity): ListenerDeviceResponseDto {
  return { id: d.id, label: d.label, createdAt: d.createdAt, lastUsedAt: d.lastUsedAt, revokedAt: d.revokedAt };
}
