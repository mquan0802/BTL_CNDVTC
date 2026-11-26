import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { RequireRole } from 'src/modules/groups/decorators/require-role.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { ExpenseCategoryResponseDto, SaveExpenseCategoryDto } from './dto/expense-category.dto';
import { ExpenseCategoriesService } from './expense-categories.service';

const GROUP_ID_PARAM = { name: 'id', description: 'UUID của nhóm', type: 'string', format: 'uuid' };
const CATEGORY_ID_PARAM = { name: 'categoryId', description: 'UUID của danh mục', type: 'string', format: 'uuid' };

@ApiTags('expense-categories')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, GroupMembershipGuard)
@Controller('groups/:id/categories')
export class ExpenseCategoriesController {
  constructor(private readonly categories: ExpenseCategoriesService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Danh mục khoản chi của nhóm (mọi thành viên)',
    responseType: ExpenseCategoryResponseDto,
    isArray: true,
    params: [GROUP_ID_PARAM]
  })
  list(@CurrentMembership() membership: GroupMemberEntity) {
    return this.categories.list(membership.groupId);
  }

  @Post()
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Tạo danh mục (trưởng nhóm)',
    bodyType: SaveExpenseCategoryDto,
    responseType: ExpenseCategoryResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  create(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: SaveExpenseCategoryDto) {
    return this.categories.create(membership.groupId, dto);
  }

  @Patch(':categoryId')
  @RequireRole(GroupMemberRole.OWNER)
  @SwaggerDoc({
    summary: 'Đổi tên danh mục (trưởng nhóm)',
    bodyType: SaveExpenseCategoryDto,
    responseType: ExpenseCategoryResponseDto,
    params: [GROUP_ID_PARAM, CATEGORY_ID_PARAM]
  })
  update(
    @CurrentMembership() membership: GroupMemberEntity,
    @Param('categoryId') categoryId: string,
    @Body() dto: SaveExpenseCategoryDto
  ) {
    return this.categories.update(membership.groupId, categoryId, dto);
  }

  @Delete(':categoryId')
  @RequireRole(GroupMemberRole.OWNER)
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xóa danh mục (trưởng nhóm) — khoản chi đang dùng về "không danh mục"',
    status: 204,
    params: [GROUP_ID_PARAM, CATEGORY_ID_PARAM]
  })
  remove(@CurrentMembership() membership: GroupMemberEntity, @Param('categoryId') categoryId: string) {
    return this.categories.remove(membership.groupId, categoryId);
  }
}
