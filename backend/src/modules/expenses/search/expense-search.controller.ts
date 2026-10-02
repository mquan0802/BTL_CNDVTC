import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { ExpenseSearchResultDto } from './dto/expense-search-result.dto';
import { SearchExpensesQueryDto } from './dto/search-expenses-query.dto';
import { ExpenseFilter, ExpenseSearchService } from './expense-search.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

@ApiTags('expenses')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, GroupMembershipGuard)
@Controller('groups/:id/expenses/search')
export class ExpenseSearchController {
  constructor(private readonly expenseSearchService: ExpenseSearchService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Tìm kiếm và lọc khoản chi, kèm tổng số tiền của tập kết quả',
    description:
      'Các điều kiện lọc kết hợp được với nhau. `totalAmount`/`totalCount` tính trên TOÀN BỘ tập kết quả đang lọc, không phải trang hiện tại. Phân trang theo con trỏ.',
    responseType: ExpenseSearchResultDto,
    params: [GROUP_ID_PARAM]
  })
  search(@CurrentMembership() membership: GroupMemberEntity, @Query() query: SearchExpensesQueryDto) {
    const filter: ExpenseFilter = {
      from: query.from ? new Date(query.from) : undefined,
      to: query.to ? new Date(query.to) : undefined,
      categoryIds: query.categories,
      paidByMemberIds: query.paidByMemberIds,
      sharedByMemberIds: query.sharedByMemberIds,
      statuses: query.statuses,
      q: query.q
    };
    return this.expenseSearchService.search(membership.groupId, filter, {
      limit: query.limit ?? 20,
      cursor: query.cursor
    });
  }
}
