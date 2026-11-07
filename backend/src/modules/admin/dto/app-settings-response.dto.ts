import { ApiProperty } from '@nestjs/swagger';
import { APP_PRIMARY_COLORS } from '../app-colors';

export class AppSettingsResponseDto {
  @ApiProperty({ example: 'Quản lý chi tiêu nhóm' })
  appName: string;

  @ApiProperty({ nullable: true })
  logoUrl: string | null;

  @ApiProperty({ enum: APP_PRIMARY_COLORS })
  primaryColor: string;

  @ApiProperty()
  updatedAt: Date;
}
