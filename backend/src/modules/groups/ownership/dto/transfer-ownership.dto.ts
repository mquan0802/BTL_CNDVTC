import { ApiProperty } from '@nestjs/swagger';
import { IsUUID } from 'class-validator';

export class TransferOwnershipDto {
  @ApiProperty({ format: 'uuid', description: 'UUID của group_member sẽ trở thành chủ nhóm mới' })
  @IsUUID()
  toMemberId: string;
}
