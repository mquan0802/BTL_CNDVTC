import { Body, Controller, Get, Patch, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AppSettingsService } from './app-settings.service';
import { AppSettingsResponseDto } from './dto/app-settings-response.dto';
import { UpdateAppSettingsDto } from './dto/update-app-settings.dto';
import { AdminGuard } from './guards/admin.guard';

/** Công khai: màn đăng nhập đọc tên và logo khi chưa có phiên. */
@ApiTags('app-settings')
@Controller('app-settings')
export class AppSettingsController {
  constructor(private readonly appSettingsService: AppSettingsService) {}

  @Get()
  @SwaggerDoc({ summary: 'Get app name, logo and primary color (public)', responseType: AppSettingsResponseDto })
  get() {
    return this.appSettingsService.get();
  }
}

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/app-settings')
export class AdminAppSettingsController {
  constructor(private readonly appSettingsService: AppSettingsService) {}

  @Patch()
  @SwaggerDoc({
    summary: 'Update app name, logo or primary color (admin)',
    bodyType: UpdateAppSettingsDto,
    responseType: AppSettingsResponseDto
  })
  update(@Body() dto: UpdateAppSettingsDto) {
    return this.appSettingsService.update(dto);
  }
}
