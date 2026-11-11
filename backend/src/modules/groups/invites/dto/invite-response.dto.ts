import { ApiProperty } from '@nestjs/swagger';
import { PublicUserResponseDto } from '../../../users/dto/user-response.dto';

export class InviteLinkResponseDto {
  @ApiProperty()
  token: string;

  @ApiProperty({ example: 'https://btl-mobile-app.onrender.com/api/v1/l/invite/abc123' })
  deepLink: string;

  @ApiProperty({ nullable: true, description: 'null = vĩnh viễn' })
  expiresAt: Date | null;
}

export class QrInviteResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  token: string;

  @ApiProperty()
  expiresAt: Date;

  @ApiProperty({ example: 'https://btl-mobile-app.onrender.com/api/v1/l/invite/abc123' })
  qrPayload: string;

  @ApiProperty({ enum: ['ACTIVE', 'EXPIRED', 'REVOKED'] })
  status: 'ACTIVE' | 'EXPIRED' | 'REVOKED';

  @ApiProperty()
  createdAt: Date;
}

export class InvitePreviewGroupDto {
  @ApiProperty()
  name: string;

  @ApiProperty({ nullable: true })
  avatarUrl: string | null;

  @ApiProperty()
  memberCount: number;
}

export class InvitePreviewResponseDto {
  @ApiProperty({ enum: ['LINK', 'QR'], description: 'LINK → nút "Gửi yêu cầu vào nhóm"; QR → nút "Vào nhóm"' })
  type: 'LINK' | 'QR';

  @ApiProperty({ type: InvitePreviewGroupDto })
  group: InvitePreviewGroupDto;

  @ApiProperty({ nullable: true })
  expiresAt: Date | null;
}

export class AcceptInviteResponseDto {
  @ApiProperty({ enum: ['PENDING', 'JOINED'] })
  status: 'PENDING' | 'JOINED';

  @ApiProperty({ required: false, description: 'Có khi status = PENDING' })
  requestId?: string;

  @ApiProperty({ required: false, description: 'Có khi status = JOINED' })
  groupId?: string;
}

export class JoinRequestResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ type: PublicUserResponseDto })
  user: PublicUserResponseDto;

  @ApiProperty()
  createdAt: Date;
}
