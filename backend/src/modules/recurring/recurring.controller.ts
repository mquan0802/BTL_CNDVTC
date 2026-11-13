import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  UseGuards
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { PageNumberPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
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
  RecurringRunResponseDto,
  UpdateRecurringRuleDto
} from './dto/recurring.dto';
import { DebtorPageDto, RemindDebtorsDto, RemindDebtorsResultDto } from './dto/debt-reminders.dto';
import { DebtRemindersService } from './debt-reminders.service';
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
  constructor(
    private readonly recurringService: RecurringService,
    private readonly debtRemindersService: DebtRemindersService
  ) {}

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
    summary: 'Ngừng hẳn quy tắc định kỳ (chủ nhóm) — bỏ qua các kỳ đang chờ',
    status: 204,
    params: [RULE_ID_PARAM]
  })
  deleteRule(@Param('id') ruleId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.deleteRule(ruleId, user.id);
  }

  @Patch('recurring-rules/:id')
  @SwaggerDoc({
    summary: 'Sửa quy tắc định kỳ (chủ nhóm) — áp dụng từ kỳ sau, kỳ đang chờ theo cấu hình mới',
    bodyType: UpdateRecurringRuleDto,
    responseType: RecurringRuleResponseDto,
    params: [RULE_ID_PARAM]
  })
  updateRule(@Param('id') ruleId: string, @CurrentUser() user: UserEntity, @Body() dto: UpdateRecurringRuleDto) {
    return this.recurringService.updateRule(ruleId, user.id, dto);
  }

  @Post('recurring-rules/:id/pause')
  @SwaggerDoc({
    summary: 'Tạm dừng quy tắc định kỳ (chủ nhóm) — giữ các kỳ đang chờ',
    responseType: RecurringRuleResponseDto,
    params: [RULE_ID_PARAM]
  })
  pauseRule(@Param('id') ruleId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.pauseRule(ruleId, user.id);
  }

  @Post('recurring-rules/:id/resume')
  @SwaggerDoc({
    summary: 'Chạy lại quy tắc đang tạm dừng (chủ nhóm) — không bù kỳ lỡ',
    responseType: RecurringRuleResponseDto,
    params: [RULE_ID_PARAM]
  })
  resumeRule(@Param('id') ruleId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.resumeRule(ruleId, user.id);
  }

  @Get('recurring-rules/:id/runs')
  @SwaggerDoc({
    summary: 'Lịch sử 50 kỳ gần nhất của một quy tắc (thành viên nhóm)',
    responseType: RecurringRunResponseDto,
    isArray: true,
    params: [RULE_ID_PARAM]
  })
  listRuns(@Param('id') ruleId: string, @CurrentUser() user: UserEntity) {
    return this.recurringService.listRuns(ruleId, user.id);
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

  @Get('groups/:id/debtors')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Người đang nợ mình trong nhóm (phân trang số trang)',
    description:
      'Lấy từ gợi ý thanh toán của cả nhóm, lọc các dòng trả cho mình. Sắp theo số tiền giảm dần, bằng tiền thì theo memberId. `remindedToday` = mình đã nhắc người này hôm nay (giờ VN).',
    responseType: DebtorPageDto,
    params: [GROUP_ID_PARAM]
  })
  listDebtors(@CurrentMembership() membership: GroupMemberEntity, @Query() query: PageNumberPaginationQueryDto) {
    return this.debtRemindersService.listDebtors(membership, query.page ?? 1, query.limit ?? 20);
  }

  @Post('groups/:id/debt-reminders')
  @HttpCode(HttpStatus.OK)
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Nhắc nợ những người đang nợ mình',
    description:
      'Gửi đúng một trong hai: `debtorMemberIds` (1–100) hoặc `all: true`. Mỗi cặp chủ nợ – người nợ tối đa 1 tin/ngày (giờ VN). Kết quả chia ba nhóm: sent, alreadyReminded, notOwing.',
    bodyType: RemindDebtorsDto,
    responseType: RemindDebtorsResultDto,
    params: [GROUP_ID_PARAM]
  })
  remindDebtors(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: RemindDebtorsDto) {
    return this.debtRemindersService.remindDebtors(membership, dto);
  }
}
