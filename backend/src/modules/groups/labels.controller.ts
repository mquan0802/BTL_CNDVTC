import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CurrentMembership } from './decorators/current-membership.decorator';
import { CreateGroupLabelDto } from './dto/create-group-label.dto';
import { GroupLabelResponseDto } from './dto/group-label-response.dto';
import { UpdateGroupLabelDto } from './dto/update-group-label.dto';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { LabelsService } from './labels.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid'
};

const LABEL_ID_PARAM = {
  name: 'labelId',
  description: 'UUID của nhãn cá nhân',
  type: 'string',
  format: 'uuid'
};

@ApiTags('labels')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class LabelsController {
  constructor(private readonly labelsService: LabelsService) {}

  @Post('labels')
  @SwaggerDoc({ summary: 'Tạo nhãn cá nhân', bodyType: CreateGroupLabelDto, responseType: GroupLabelResponseDto })
  createLabel(@CurrentUser() user: UserEntity, @Body() dto: CreateGroupLabelDto) {
    return this.labelsService.createLabel(user.id, dto);
  }

  @Get('labels')
  @SwaggerDoc({ summary: 'Danh sách nhãn cá nhân', responseType: GroupLabelResponseDto, isArray: true })
  listLabels(@CurrentUser() user: UserEntity) {
    return this.labelsService.listLabels(user.id);
  }

  @Patch('labels/:id')
  @SwaggerDoc({
    summary: 'Sửa nhãn cá nhân',
    bodyType: UpdateGroupLabelDto,
    responseType: GroupLabelResponseDto,
    params: [{ name: 'id', description: 'UUID của nhãn cá nhân', type: 'string', format: 'uuid' }]
  })
  updateLabel(@CurrentUser() user: UserEntity, @Param('id') labelId: string, @Body() dto: UpdateGroupLabelDto) {
    return this.labelsService.updateLabel(user.id, labelId, dto);
  }

  @Delete('labels/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xóa nhãn cá nhân và các liên kết với nhóm',
    status: 204,
    params: [{ name: 'id', description: 'UUID của nhãn cá nhân', type: 'string', format: 'uuid' }]
  })
  deleteLabel(@CurrentUser() user: UserEntity, @Param('id') labelId: string) {
    return this.labelsService.deleteLabel(user.id, labelId);
  }

  @Post('groups/:id/labels/:labelId')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Gắn nhãn cá nhân vào nhóm',
    responseType: GroupLabelResponseDto,
    params: [GROUP_ID_PARAM, LABEL_ID_PARAM]
  })
  addLabelToGroup(@CurrentMembership() membership: GroupMemberEntity, @Param('labelId') labelId: string) {
    return this.labelsService.addLabelToGroup(membership.userId, membership.groupId, labelId);
  }

  @Delete('groups/:id/labels/:labelId')
  @UseGuards(GroupMembershipGuard)
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Gỡ nhãn cá nhân khỏi nhóm',
    status: 204,
    params: [GROUP_ID_PARAM, LABEL_ID_PARAM]
  })
  removeLabelFromGroup(@CurrentMembership() membership: GroupMemberEntity, @Param('labelId') labelId: string) {
    return this.labelsService.removeLabelFromGroup(membership.userId, membership.groupId, labelId);
  }
}
