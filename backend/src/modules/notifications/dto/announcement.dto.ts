import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsISO8601, IsOptional, IsString, Length, Matches } from 'class-validator';
import { AnnouncementStatus } from '../entities/announcement.entity';

export const ANNOUNCEMENT_STATUSES: AnnouncementStatus[] = ['DRAFT', 'SCHEDULED', 'SENT'];

export class CreateAnnouncementDto {
  @ApiProperty({ example: 'Bảo trì hệ thống' })
  @IsString()
  @Length(1, 200)
  title: string;

  @ApiProperty({ example: 'Hệ thống sẽ bảo trì lúc 2h sáng ngày mai.' })
  @IsString()
  @Length(1, 2000)
  body: string;
}

export class UpdateAnnouncementDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 200)
  title?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 2000)
  body?: string;
}

export class ScheduleAnnouncementDto {
  @ApiProperty({ example: '2026-11-13T02:00:00.000Z', description: 'ISO 8601 có múi giờ (Z hoặc ±hh:mm)' })
  @IsISO8601({ strict: true })
  @Matches(/(?:Z|[+-]\d{2}:\d{2})$/i, { message: 'sendAt phải có múi giờ' })
  sendAt: string;
}

export class ListAnnouncementsQueryDto {
  @ApiProperty({ enum: ANNOUNCEMENT_STATUSES })
  @IsIn(ANNOUNCEMENT_STATUSES)
  status: AnnouncementStatus;
}

export class AnnouncementResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() title: string;
  @ApiProperty() body: string;
  @ApiProperty({ enum: ANNOUNCEMENT_STATUSES }) status: AnnouncementStatus;
  @ApiProperty({ nullable: true }) sendAt: string | null;
  @ApiProperty({ nullable: true }) sentAt: string | null;
  @ApiProperty({ nullable: true, description: 'Số tin FCM nhận để gửi đi; null = đang gửi hoặc bị ngắt' })
  pushedCount: number | null;
  @ApiProperty({ nullable: true }) failedCount: number | null;
  @ApiProperty() createdAt: string;
  @ApiProperty() updatedAt: string;
}
