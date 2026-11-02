import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AdminGroupsService } from './admin-groups.service';
import { AdminGroupPageDto } from './dto/admin-group.dto';
import { AdminListQueryDto } from './dto/admin-list-query.dto';
import { AdminGuard } from './guards/admin.guard';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/groups')
export class AdminGroupsController {
  constructor(private readonly adminGroupsService: AdminGroupsService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Danh sách nhóm kèm số thành viên, mới tạo trước, phân trang con trỏ (admin)',
    responseType: AdminGroupPageDto
  })
  list(@Query() query: AdminListQueryDto) {
    return this.adminGroupsService.list(query);
  }
}
