import { Body, Controller, Get, HttpCode, HttpStatus, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  DebtBookExpensePageDto,
  DebtBookExpensesQueryDto,
  FriendDebtResponseDto,
  OpenHiddenGroupDto,
  OpenHiddenGroupResponseDto
} from './dto/hidden-groups.dto';
import { HiddenGroupsService } from './hidden-groups.service';

@ApiTags('hidden-groups')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('hidden-groups')
export class HiddenGroupsController {
  constructor(private readonly hiddenGroups: HiddenGroupsService) {}

  @Post()
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Tìm hoặc tạo nhóm ẩn (tab Chi riêng) cho mình và các bạn được chọn',
    description: 'Idempotent theo tập người. Sau đó ghi khoản qua POST /groups/:id/expenses như nhóm thường.',
    bodyType: OpenHiddenGroupDto,
    responseType: OpenHiddenGroupResponseDto
  })
  open(@CurrentUser() user: UserEntity, @Body() dto: OpenHiddenGroupDto): Promise<{ groupId: string }> {
    return this.hiddenGroups.openHiddenGroup(user.id, dto.memberUserIds);
  }

  @Get('expenses')
  @SwaggerDoc({
    summary: 'Khoản chi ở tab Chi riêng: khoản còn hiệu lực trong mọi nhóm ẩn của mình',
    description: 'Mới nhất trước (theo ngày chi). Phân trang bằng con trỏ: truyền nextCursor của trang trước.',
    responseType: DebtBookExpensePageDto,
    queryParams: [
      { name: 'cursor', required: false, type: 'string' },
      { name: 'limit', required: false, type: 'integer', minimum: 1, maximum: 50, example: 20 },
      { name: 'paidBy', required: false, type: 'string', enum: ['me', 'others'] },
      { name: 'q', required: false, type: 'string' },
      { name: 'from', required: false, type: 'string', format: 'date-time' },
      { name: 'to', required: false, type: 'string', format: 'date-time' }
    ]
  })
  listExpenses(
    @CurrentUser() user: UserEntity,
    @Query() query: DebtBookExpensesQueryDto
  ): Promise<DebtBookExpensePageDto> {
    return this.hiddenGroups.listExpenses(user.id, query.limit, query.cursor, {
      paidBy: query.paidBy,
      from: query.from,
      to: query.to,
      q: query.q
    });
  }

  @Get('debts')
  @SwaggerDoc({
    summary: 'Số nợ ròng với từng người bạn qua các nhóm ẩn',
    description: 'Tính từ gợi ý thanh toán của từng nhóm ẩn. Người đã cân bằng vẫn có dòng (netAmount "0").',
    responseType: FriendDebtResponseDto,
    isArray: true
  })
  listDebts(@CurrentUser() user: UserEntity): Promise<FriendDebtResponseDto[]> {
    return this.hiddenGroups.listDebts(user.id);
  }
}
