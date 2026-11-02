import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import {
  CategoryStatisticsDto,
  GroupStatisticsSummaryDto,
  MemberStatisticsDto,
  PersonalStatisticsDto,
  StatisticsGranularity,
  StatisticsQueryDto,
  TimelineStatisticsDto,
  TimelineStatisticsQueryDto
} from './dto/statistics.dto';
import { StatisticsService } from './statistics.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid'
};

const DATE_QUERY_PARAMS = [
  { name: 'from', required: false, type: String, format: 'date-time', description: 'Thời điểm bắt đầu' },
  { name: 'to', required: false, type: String, format: 'date-time', description: 'Thời điểm kết thúc' }
];

@ApiTags('statistics')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class StatisticsController {
  constructor(private readonly statisticsService: StatisticsService) {}

  @Get('groups/:id/statistics/summary')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Tổng quan chi tiêu của nhóm trong khoảng thời gian',
    responseType: GroupStatisticsSummaryDto,
    params: [GROUP_ID_PARAM],
    queryParams: DATE_QUERY_PARAMS
  })
  getGroupSummary(@CurrentMembership() membership: GroupMemberEntity, @Query() query: StatisticsQueryDto) {
    return this.statisticsService.getGroupSummary(membership.groupId, query);
  }

  @Get('groups/:id/statistics/by-category')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Thống kê chi tiêu theo danh mục',
    responseType: CategoryStatisticsDto,
    isArray: true,
    params: [GROUP_ID_PARAM],
    queryParams: DATE_QUERY_PARAMS
  })
  getByCategory(@CurrentMembership() membership: GroupMemberEntity, @Query() query: StatisticsQueryDto) {
    return this.statisticsService.getByCategory(membership.groupId, query);
  }

  @Get('groups/:id/statistics/timeline')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Diễn biến chi tiêu của nhóm theo thời gian',
    description: 'Các kỳ ngày, tuần và tháng được tính theo múi giờ Asia/Ho_Chi_Minh.',
    responseType: TimelineStatisticsDto,
    isArray: true,
    params: [GROUP_ID_PARAM],
    queryParams: [
      ...DATE_QUERY_PARAMS,
      {
        name: 'granularity',
        required: false,
        enum: Object.values(StatisticsGranularity),
        description: 'Mức gom dữ liệu, mặc định day'
      }
    ]
  })
  getTimeline(@CurrentMembership() membership: GroupMemberEntity, @Query() query: TimelineStatisticsQueryDto) {
    return this.statisticsService.getTimeline(membership.groupId, {
      ...query,
      granularity: query.granularity ?? StatisticsGranularity.DAY
    });
  }

  @Get('groups/:id/statistics/by-member')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'So sánh số tiền đã trả và phải chịu theo thành viên',
    responseType: MemberStatisticsDto,
    isArray: true,
    params: [GROUP_ID_PARAM],
    queryParams: DATE_QUERY_PARAMS
  })
  getByMember(@CurrentMembership() membership: GroupMemberEntity, @Query() query: StatisticsQueryDto) {
    return this.statisticsService.getByMember(membership.groupId, query);
  }

  @Get('users/me/statistics')
  @SwaggerDoc({
    summary: 'Thống kê phần chi tiêu cá nhân trên các nhóm đang tham gia',
    responseType: PersonalStatisticsDto,
    queryParams: DATE_QUERY_PARAMS
  })
  getPersonalStatistics(@CurrentUser() user: UserEntity, @Query() query: StatisticsQueryDto) {
    return this.statisticsService.getPersonalStatistics(user.id, query);
  }
}
