import { Body, Controller, HttpCode, HttpStatus, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard';
import { CurrentMembership } from '../decorators/current-membership.decorator';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { RequireRole } from '../decorators/require-role.decorator';
import { GroupDetailResponseDto } from '../dto/group-response.dto';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupMembershipGuard } from '../guards/group-membership.guard';
import { TransferOwnershipDto } from './dto/transfer-ownership.dto';
import { OwnershipService } from './ownership.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

@ApiTags('groups')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, GroupMembershipGuard)
@Controller('groups')
export class OwnershipController {
  constructor(private readonly ownershipService: OwnershipService) {}

  @Post(':id/transfer-ownership')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Chuyển quyền chủ nhóm cho một thành viên khác',
    bodyType: TransferOwnershipDto,
    responseType: GroupDetailResponseDto,
    params: [GROUP_ID_PARAM]
  })
  transferOwnership(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: TransferOwnershipDto) {
    return this.ownershipService.transferOwnership(membership.groupId, membership, dto.toMemberId);
  }

  @Post(':id/leave')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Rời nhóm', status: 204, params: [GROUP_ID_PARAM] })
  leaveGroup(@CurrentMembership() membership: GroupMemberEntity) {
    return this.ownershipService.leaveGroup(membership.groupId, membership);
  }
}
