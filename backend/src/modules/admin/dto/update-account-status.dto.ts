import { ApiProperty } from '@nestjs/swagger';
import { IsIn } from 'class-validator';
import { UserEntity } from '../../auth/entities/user.entity';

export class UpdateAccountStatusDto {
  @ApiProperty({ enum: ['ACTIVE', 'LOCKED'] })
  @IsIn(['ACTIVE', 'LOCKED'])
  status: UserEntity['status'];
}
