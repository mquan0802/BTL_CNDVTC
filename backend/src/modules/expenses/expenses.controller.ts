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
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import {
  CreateAdjustmentDto,
  CreateExpenseDto,
  ExpenseListPageDto,
  ExpenseResponseDto,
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
    @Body() dto: CreateExpenseDto
  ) {
    return this.expensesService.createExpense(membership.groupId, user.id, dto);
  }

  @Get('groups/:id/expenses')
  @UseGuards(GroupMembershipGuard)
  @ApiQuery({
    name: 'limit',
    type: Number,
    required: false,
    description: 'Số phần tử trên trang (1-100, mặc định 20)',
    example: 20
  })
  @ApiQuery({
    name: 'cursor',
    type: String,
    required: false,
    description: 'Con trỏ từ `nextCursor` của trang trước (phân trang con trỏ DESC theo spentAt, id)'
  })
  @SwaggerDoc({
    summary: 'Danh sách khoản chi của nhóm (phân trang con trỏ)',
    description:
      'Danh sách khoản chi theo thứ tự spentAt DESC, id DESC. Trả về `nextCursor` để lấy trang kế tiếp. Khi hết dữ liệu nextCursor = null.',
    responseType: ExpenseListPageDto,
    params: [GROUP_ID_PARAM]
  })
  listExpenses(
    @CurrentMembership() membership: GroupMemberEntity,
    @Query('limit') limit?: string,
    @Query('cursor') cursor?: string
  ) {
    return this.expensesService.listExpenses(membership.groupId, limit, cursor);
  }

  @Get('expenses/:id')
  @SwaggerDoc({
    summary: 'Chi tiết khoản chi kèm shares và khoản chi điều chỉnh liên quan',
    responseType: ExpenseResponseDto,
    params: [EXPENSE_ID_PARAM]
  })
  getExpense(@Param('id') expenseId: string) {
    return this.expensesService.getExpenseDetail(expenseId);
  }

  @Patch('expenses/:id')
  @SwaggerDoc({
    summary: 'Sửa khoản chi (chỉ ACTIVE, chỉ người tạo, kèm version cho khóa lạc quan)',
    description:
      'PATCH phải kèm `version` nhận được từ GET gần nhất. Nếu version không khớp trả về 409 VERSION_CONFLICT. Khoản chi LOCKED không thể sửa trực tiếp — dùng API tạo adjustment thay thế.',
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

  @Post('expenses/:id/adjustment')
  @SwaggerDoc({
    summary: 'Tạo khoản chi điều chỉnh cho khoản chi LOCKED/ACTIVE',
    description:
      'delta cho phép âm (giảm) hoặc dương (tăng). Phần chia được tăng/giảm tỷ lệ theo phần chia gốc. Khoản chi mới được sinh ra với `adjustsExpenseId` liên kết ngược về khoản chi gốc. Chỉ người tạo gốc mới được quyền điều chỉnh.',
    bodyType: CreateAdjustmentDto,
    responseType: ExpenseResponseDto,
    status: 201,
    params: [EXPENSE_ID_PARAM]
  })
  createAdjustment(@Param('id') expenseId: string, @CurrentUser() user: UserEntity, @Body() dto: CreateAdjustmentDto) {
    return this.expensesService.createAdjustment(expenseId, user.id, dto);
  }
}
