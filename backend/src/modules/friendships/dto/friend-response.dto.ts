import { ApiProperty } from '@nestjs/swagger';
import { PublicUserResponseDto } from '../../users/dto/user-response.dto';

export class FriendResponseDto extends PublicUserResponseDto {
  @ApiProperty()
  friendDate: Date;
}

export class FriendRequestResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ type: PublicUserResponseDto })
  sender: PublicUserResponseDto;

  @ApiProperty()
  createdAt: Date;
}
