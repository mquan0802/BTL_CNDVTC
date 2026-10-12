import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CurrentMembership } from './decorators/current-membership.decorator';
import { GroupMemberRole } from './constants/group-member-role.constant';
import { RequireRole } from './decorators/require-role.decorator';
import { AddMemberDto } from './dto/add-member.dto';
import { CreateGroupDto } from './dto/create-group.dto';
import {
  GroupDetailResponseDto,
  GroupMemberResponseDto,
  GroupSettingsResponseDto,
  MyGroupSummaryResponseDto
} from './dto/group-response.dto';
import { UpdateGroupDto } from './dto/update-group.dto';
import { UpdateGroupSettingsDto } from './dto/update-group-settings.dto';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsService } from './groups.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

const MEMBER_ID_PARAM = {
  name: 'memberId',
  description: 'UUID của thành viên trong nhóm',
  type: 'string',
  format: 'uuid',
  example: '22222222-2222-4222-8222-222222222222'
};

@ApiTags('groups')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('groups')
export class GroupsController {
  constructor(private readonly groupsService: GroupsService) {}

  @Post()
  @SwaggerDoc({
    summary: 'Tạo nhóm mới',
    bodyType: CreateGroupDto,
    responseType: GroupDetailResponseDto,
    status: 201
  })
  createGroup(@CurrentUser() user: UserEntity, @Body() dto: CreateGroupDto) {
    return this.groupsService.createGroup(user.id, dto);
  }

  @Get()
  @SwaggerDoc({
    summary: 'Danh sách nhóm mình đang tham gia (kèm số dư của mình trong từng nhóm)',
    responseType: MyGroupSummaryResponseDto,
    isArray: true
  })
  listMyGroups(@CurrentUser() user: UserEntity) {
    return this.groupsService.listMyGroups(user.id);
  }

  @Get(':id')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Chi tiết nhóm',
    responseType: GroupDetailResponseDto,
    params: [GROUP_ID_PARAM]
  })
  getGroupDetail(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.getGroupDetail(membership.groupId, membership.role, membership.userId);
  }

  @Patch(':id')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Sửa thông tin nhóm',
    bodyType: UpdateGroupDto,
    responseType: GroupDetailResponseDto,
    params: [GROUP_ID_PARAM]
  })
  updateGroup(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: UpdateGroupDto) {
    return this.groupsService.updateGroup(membership.groupId, dto, membership.userId);
  }

  @Patch(':id/settings')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Sửa cấu hình nhóm (duyệt yêu cầu vào nhóm hay tự động thêm)',
    bodyType: UpdateGroupSettingsDto,
    responseType: GroupSettingsResponseDto,
    params: [GROUP_ID_PARAM]
  })
  updateGroupSettings(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: UpdateGroupSettingsDto) {
    return this.groupsService.updateSettings(membership.groupId, dto);
  }

  @Post(':id/members')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Thêm thành viên vào nhóm',
    bodyType: AddMemberDto,
    responseType: GroupMemberResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  addMember(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: AddMemberDto) {
    return this.groupsService.addMember(membership.groupId, dto.userId, membership.userId);
  }

  @Delete(':id/members/:memberId')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xóa thành viên khỏi nhóm',
    status: 204,
    params: [GROUP_ID_PARAM, MEMBER_ID_PARAM]
  })
  removeMember(@CurrentMembership() membership: GroupMemberEntity, @Param('memberId') memberId: string) {
    return this.groupsService.removeMember(membership.groupId, memberId, membership.id, membership.userId);
  }

  @Post(':id/archive')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Lưu trữ nhóm',
    responseType: GroupDetailResponseDto,
    params: [GROUP_ID_PARAM]
  })
  archiveGroup(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.archiveGroup(membership.groupId, membership.userId);
  }

  @Post(':id/unarchive')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Bỏ lưu trữ nhóm',
    responseType: GroupDetailResponseDto,
    params: [GROUP_ID_PARAM]
  })
  unarchiveGroup(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.unarchiveGroup(membership.groupId, membership.userId);
  }
}
