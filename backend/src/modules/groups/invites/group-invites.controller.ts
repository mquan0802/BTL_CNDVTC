import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ResponseMessage } from 'src/common/decorators/response-message.decorator';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../../auth/decorators/current-user.decorator';
import { UserEntity } from '../../auth/entities/user.entity';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard';
import { CurrentMembership } from '../decorators/current-membership.decorator';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { RequireRole } from '../decorators/require-role.decorator';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupMembershipGuard } from '../guards/group-membership.guard';
import { CreateQrInviteDto } from './dto/create-qr-invite.dto';
import { InviteLinkResponseDto, JoinRequestResponseDto, QrInviteResponseDto } from './dto/invite-response.dto';
import { RotateInviteLinkDto } from './dto/rotate-invite-link.dto';
import { GroupInvitesService } from './group-invites.service';
import { JoinRequestsService } from './join-requests.service';

const GROUP_ID_PARAM = { name: 'id', description: 'UUID của nhóm', type: 'string', format: 'uuid' };
const INVITE_ID_PARAM = { name: 'inviteId', description: 'UUID của mã QR mời', type: 'string', format: 'uuid' };
const REQUEST_ID_PARAM = {
  name: 'requestId',
  description: 'UUID của yêu cầu vào nhóm',
  type: 'string',
  format: 'uuid'
};

@ApiTags('group-invites')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, GroupMembershipGuard)
@Controller('groups')
export class GroupInvitesController {
  constructor(
    private readonly invitesService: GroupInvitesService,
    private readonly joinRequestsService: JoinRequestsService
  ) {}

  @Get(':id/invite-link')
  @SwaggerDoc({
    summary: 'Lấy deep link mời vào nhóm (mọi thành viên đang hoạt động, xem Mục 7.2)',
    responseType: InviteLinkResponseDto,
    params: [GROUP_ID_PARAM]
  })
  @ResponseMessage('Lấy link mời thành công')
  getInviteLink(@CurrentMembership() membership: GroupMemberEntity, @CurrentUser() user: UserEntity) {
    return this.invitesService.getOrCreateLink(membership.groupId, user.id);
  }

  @Post(':id/invite-link/rotate')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Tạo lại deep link — link cũ mất hiệu lực ngay',
    bodyType: RotateInviteLinkDto,
    responseType: InviteLinkResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  @ResponseMessage('Tạo lại link mời thành công')
  rotateInviteLink(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Body() dto: RotateInviteLinkDto
  ) {
    return this.invitesService.rotateLink(membership.groupId, user.id, dto.expiresAt);
  }

  @Post(':id/invite-qrs')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Tạo mã QR mời vào nhóm, có hạn dùng',
    bodyType: CreateQrInviteDto,
    responseType: QrInviteResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  @ResponseMessage('Tạo mã QR mời thành công')
  createQrInvite(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Body() dto: CreateQrInviteDto
  ) {
    return this.invitesService.createQr(membership.groupId, user.id, dto.expiresAt);
  }

  @Get(':id/invite-qrs')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Danh sách mã QR mời kèm trạng thái',
    responseType: QrInviteResponseDto,
    params: [GROUP_ID_PARAM]
  })
  @ResponseMessage('Lấy danh sách mã QR thành công')
  listQrInvites(@CurrentMembership() membership: GroupMemberEntity) {
    return this.invitesService.listQrs(membership.groupId);
  }

  @Post(':id/invite-qrs/:inviteId/revoke')
  @RequireRole(GroupMemberRole.OWNER)
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({ summary: 'Thu hồi mã QR mời', status: 204, params: [GROUP_ID_PARAM, INVITE_ID_PARAM] })
  @ResponseMessage('Thu hồi mã QR thành công')
  revokeQrInvite(@CurrentMembership() membership: GroupMemberEntity, @Param('inviteId') inviteId: string) {
    return this.invitesService.revokeQr(membership.groupId, inviteId);
  }

  @Get(':id/join-requests')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Yêu cầu vào nhóm đang chờ duyệt',
    responseType: JoinRequestResponseDto,
    params: [GROUP_ID_PARAM]
  })
  @ResponseMessage('Lấy danh sách yêu cầu vào nhóm thành công')
  listJoinRequests(@CurrentMembership() membership: GroupMemberEntity) {
    return this.joinRequestsService.listPending(membership.groupId);
  }

  @Post(':id/join-requests/:requestId/approve')
  @RequireRole(GroupMemberRole.OWNER)
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Duyệt yêu cầu vào nhóm', status: 204, params: [GROUP_ID_PARAM, REQUEST_ID_PARAM] })
  approveJoinRequest(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Param('requestId') requestId: string
  ) {
    return this.joinRequestsService.approve(membership.groupId, requestId, user.id);
  }

  @Post(':id/join-requests/:requestId/reject')
  @RequireRole(GroupMemberRole.OWNER)
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Từ chối yêu cầu vào nhóm', status: 204, params: [GROUP_ID_PARAM, REQUEST_ID_PARAM] })
  rejectJoinRequest(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Param('requestId') requestId: string
  ) {
    return this.joinRequestsService.reject(membership.groupId, requestId, user.id);
  }
}
