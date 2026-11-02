import { Controller, Get, HttpCode, HttpStatus, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ResponseMessage } from 'src/common/decorators/response-message.decorator';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AdminUsersService } from './admin-users.service';
import { AdminListQueryDto } from './dto/admin-list-query.dto';
import { AdminUserDto, AdminUserPageDto } from './dto/admin-user.dto';
import { AdminGuard } from './guards/admin.guard';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/users')
export class AdminUsersController {
  constructor(private readonly adminUsersService: AdminUsersService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Danh sách người dùng, mới tạo trước, phân trang con trỏ (admin)',
    responseType: AdminUserPageDto
  })
  list(@Query() query: AdminListQueryDto) {
    return this.adminUsersService.list(query);
  }

  @Post(':id/lock')
  @HttpCode(HttpStatus.OK)
  @ResponseMessage('Đã khóa tài khoản')
  @SwaggerDoc({
    summary: 'Khóa tài khoản và thu hồi ngay mọi refresh token của người đó (admin)',
    description: 'Không khóa được tài khoản quản trị viên (409 ADMIN_ACCOUNT_NOT_LOCKABLE).',
    responseType: AdminUserDto
  })
  lock(@Param('id') id: string) {
    return this.adminUsersService.lockUser(id);
  }

  @Post(':id/unlock')
  @HttpCode(HttpStatus.OK)
  @ResponseMessage('Đã mở khóa tài khoản')
  @SwaggerDoc({
    summary: 'Mở khóa tài khoản — người dùng phải đăng nhập lại (admin)',
    responseType: AdminUserDto
  })
  unlock(@Param('id') id: string) {
    return this.adminUsersService.unlockUser(id);
  }
}
