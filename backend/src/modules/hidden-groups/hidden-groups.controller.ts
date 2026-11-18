import { Body, Controller, Get, HttpCode, HttpStatus, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { FriendDebtResponseDto, OpenHiddenGroupDto, OpenHiddenGroupResponseDto } from './dto/hidden-groups.dto';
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
    summary: 'Tìm hoặc tạo nhóm ẩn (tab Sổ nợ) cho mình và các bạn được chọn',
    description: 'Idempotent theo tập người. Sau đó ghi khoản qua POST /groups/:id/expenses như nhóm thường.',
    bodyType: OpenHiddenGroupDto,
    responseType: OpenHiddenGroupResponseDto
  })
  open(@CurrentUser() user: UserEntity, @Body() dto: OpenHiddenGroupDto): Promise<{ groupId: string }> {
    return this.hiddenGroups.openHiddenGroup(user.id, dto.memberUserIds);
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
