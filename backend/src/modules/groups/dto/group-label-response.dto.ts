import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class GroupLabelResponseDto {
  @ApiProperty({ format: 'uuid' })
  id: string;

  @ApiProperty({ example: 'Du lịch' })
  title: string;

  @ApiPropertyOptional({ example: 'flight', nullable: true })
  icon: string | null;

  @ApiPropertyOptional({ example: '#FF5733', nullable: true })
  color: string | null;

  @ApiProperty()
  createdAt: Date;
}
