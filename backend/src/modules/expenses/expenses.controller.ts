import {
  Body,
  Controller,
  Delete,
  Get,
  Headers,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  UseGuards
} from '@nestjs/common';
import { ApiBearerAuth, ApiHeader, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import {
  CreateExpenseDto,
  ExpenseListPageDto,
  ExpenseResponseDto,
  ExpenseTotalSpentDto,
  UpdateExpenseDto
} from './dto/expense.dto';
import { ExpensesService } from './expenses.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

const EXPENSE_ID_PARAM = {
  name: 'id',
  description: 'UUID của khoản chi',
  type: 'string',
  format: 'uuid',
  example: '33333333-3333-4333-8333-333333333333'
};

@ApiTags('expenses')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class ExpensesController {
  constructor(private readonly expensesService: ExpensesService) {}

  @Post('groups/:id/expenses')
  @UseGuards(GroupMembershipGuard)
  @ApiHeader({
    name: 'Idempotency-Key',
    required: false,
    description:
      'Khóa chống trùng (QT-23), 1–128 ký tự, do thiết bị sinh lúc xếp hàng thao tác. Gửi lại cùng khóa thì trả khoản chi đã tạo lần trước, không ghi thêm. Khóa đã thuộc người dùng khác → 409 IDEMPOTENCY_KEY_REUSED.'
  })
  @SwaggerDoc({
    summary: 'Tạo khoản chi mới trong nhóm (4 kiểu chia)',
    description:
      'Tạo khoản chi với 1 trong 4 kiểu chia: EQUAL (đều), EXACT (số tiền cụ thể), PERCENTAGE (phần trăm), SHARE (số suất). Toàn bộ ghi EXPENSE + SHARE + LEDGER nằm trong 1 transaction. Đẩy notification bất đồng bộ sau transaction.',
    bodyType: CreateExpenseDto,
    responseType: ExpenseResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  createExpense(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Body() dto: CreateExpenseDto,
    @Headers('idempotency-key') idempotencyKey: string | undefined
  ) {
    return this.expensesService.createExpenseOnce(membership.groupId, user.id, dto, idempotencyKey);
  }

  @Get('groups/:id/expenses')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Danh sách khoản chi của nhóm (phân trang con trỏ)',
    description:
      'Danh sách khoản chi theo thứ tự spentAt DESC, id DESC. Trả về `nextCursor` để lấy trang kế tiếp. Khi hết dữ liệu nextCursor = null.',
    responseType: ExpenseListPageDto,
    params: [GROUP_ID_PARAM]
  })
  listExpenses(@CurrentMembership() membership: GroupMemberEntity, @Query() query: CursorPaginationQueryDto) {
    return this.expensesService.listExpenses(membership.groupId, query.limit, query.cursor);
  }

  @Get('groups/:id/expenses/total')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Tổng chi tiêu của nhóm',
    description: 'Tổng MoneyString các khoản chi ACTIVE + LOCKED (không tính đã xóa), dùng cho thẻ tổng quan nhóm.',
    responseType: ExpenseTotalSpentDto,
    params: [GROUP_ID_PARAM]
  })
  getTotalSpent(@CurrentMembership() membership: GroupMemberEntity) {
    return this.expensesService.getTotalSpent(membership.groupId).then((total) => ({ total }));
  }

  @Get('expenses/:id')
  @SwaggerDoc({
    summary: 'Chi tiết khoản chi kèm shares và khoản chi điều chỉnh liên quan',
    responseType: ExpenseResponseDto,
    params: [EXPENSE_ID_PARAM]
  })
  getExpense(@Param('id') expenseId: string, @CurrentUser() user: UserEntity) {
    return this.expensesService.getExpenseDetail(expenseId, user.id);
  }

  @Patch('expenses/:id')
  @SwaggerDoc({
    summary: 'Sửa khoản chi (chỉ người tạo, kèm version cho khóa lạc quan)',
    description:
      'PATCH phải kèm `version` nhận được từ GET gần nhất. Nếu version không khớp trả về 409 VERSION_CONFLICT. Khoản chi LOCKED chỉ sửa được mô tả, danh mục, ảnh hóa đơn (QT-16); muốn sửa số tiền thì tạo khoản chi mới để bù (Mục 7.4). Đổi số tiền/người trả của khoản chi PERCENTAGE/SHARE phải gửi kèm `split`.',
    bodyType: UpdateExpenseDto,
    responseType: ExpenseResponseDto,
    params: [EXPENSE_ID_PARAM]
  })
  updateExpense(@Param('id') expenseId: string, @CurrentUser() user: UserEntity, @Body() dto: UpdateExpenseDto) {
    return this.expensesService.updateExpense(expenseId, user.id, dto);
  }

  @Delete('expenses/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xóa mềm khoản chi (chỉ ACTIVE, chỉ người tạo)',
    description:
      'Xóa mềm = chuyển status sang DELETED. Khoản chi vẫn còn trong nhật ký LEDGER và có thể xem lịch sử, nhưng không tham gia tính số dư nữa.',
    status: 204,
    params: [EXPENSE_ID_PARAM]
  })
  deleteExpense(@Param('id') expenseId: string, @CurrentUser() user: UserEntity) {
    return this.expensesService.deleteExpense(expenseId, user.id);
  }
}
