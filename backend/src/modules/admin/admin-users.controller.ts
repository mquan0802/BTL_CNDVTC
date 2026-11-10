import { Body, Controller, HttpCode, HttpStatus, Param, Patch, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AuthService } from '../auth/auth.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from './guards/admin.guard';
import { UpdateAccountStatusDto } from './dto/update-account-status.dto';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/users')
export class AdminUsersController {
  constructor(private readonly authService: AuthService) {}

  @Patch(':id/status')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Khóa hoặc mở khóa tài khoản (khóa sẽ thu hồi toàn bộ refresh token)',
    bodyType: UpdateAccountStatusDto,
    status: 204
  })
  async updateStatus(@Param('id') userId: string, @Body() dto: UpdateAccountStatusDto): Promise<void> {
    await this.authService.setAccountStatus(userId, dto.status);
  }
}
