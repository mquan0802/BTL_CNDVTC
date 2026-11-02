import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { RequireRole } from 'src/modules/groups/decorators/require-role.decorator';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import {
  ConfirmRecurringRunDto,
  CreateRecurringRuleDto,
  PendingRecurringRunResponseDto,
  RecurringRuleResponseDto,
  RecurringRunResponseDto
} from './dto/recurring.dto';
import { RecurringService } from './recurring.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid'
};

const RULE_ID_PARAM = {
  name: 'id',
  description: 'UUID của quy tắc định kỳ',
  type: 'string',
  format: 'uuid'
};

const RUN_ID_PARAM = {
  name: 'id',
  description: 'UUID của kỳ chi tiêu định kỳ',
  type: 'string',
  format: 'uuid'
};

@ApiTags('recurring')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class RecurringController {
  constructor(private readonly recurringService: RecurringService) {}

  @Post('groups/:id/recurring-rules')
  @UseGuards(GroupMembershipGuard)
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Tạo quy tắc chi tiêu định kỳ (chủ nhóm)',
    bodyType: CreateRecurringRuleDto,
    responseType: RecurringRuleResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  createRule(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Body() dto: CreateRecurringRuleDto
  ) {
    return this.recurringService.createRule(membership.groupId, user.id, dto);
  }

  @Get('groups/:id/recurring-rules')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Danh sách quy tắc chi tiêu định kỳ đang hoạt động',
    responseType: RecurringRuleResponseDto,
    isArray: true,
    params: [GROUP_ID_PARAM]
  })
  listRules(@CurrentMembership() membership: GroupMemberEntity) {
    return this.recurringService.listRules(membership.groupId);
  }

  @Delete('recurring-rules/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Ngừng quy tắc chi tiêu định kỳ (chủ nhóm)',
    status: 204,
    params: [RULE_ID_PARAM]
  })
  deleteRule(@Param('id') ruleId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.deleteRule(ruleId, user.id);
  }

  @Get('recurring-rules/pending')
  @SwaggerDoc({
    summary: 'Các kỳ chi tiêu định kỳ đang chờ người phụ trách xác nhận',
    responseType: PendingRecurringRunResponseDto,
    isArray: true
  })
  listPendingRuns(@CurrentUser() user: UserEntity) {
    return this.recurringService.listPendingRuns(user.id);
  }

  @Post('recurring-runs/:id/confirm')
  @SwaggerDoc({
    summary: 'Xác nhận số tiền thực tế và tạo khoản chi',
    bodyType: ConfirmRecurringRunDto,
    responseType: RecurringRunResponseDto,
    params: [RUN_ID_PARAM]
  })
  confirmRun(@Param('id') runId: string, @CurrentUser() user: UserEntity, @Body() dto: ConfirmRecurringRunDto) {
    return this.recurringService.confirmRun(runId, user.id, dto);
  }

  @Post('recurring-runs/:id/skip')
  @SwaggerDoc({
    summary: 'Bỏ qua kỳ chi tiêu định kỳ đang chờ',
    responseType: RecurringRunResponseDto,
    params: [RUN_ID_PARAM]
  })
  skipRun(@Param('id') runId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.skipRun(runId, user.id);
  }
}
