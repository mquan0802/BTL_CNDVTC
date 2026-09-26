import { Controller, Get, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../../auth/decorators/current-user.decorator';
import { UserEntity } from '../../auth/entities/user.entity';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard';
import { AcceptInviteResponseDto, InvitePreviewResponseDto } from './dto/invite-response.dto';
import { GroupInvitesService } from './group-invites.service';

const TOKEN_PARAM = { name: 'token', description: 'Token trong liên kết mời', type: 'string' };

/**
 * Xem trước là công khai (không gắn guard — codebase không có guard toàn cục),
 * còn accept bắt buộc đăng nhập (Mục 7.2).
 */
@ApiTags('invites')
@Controller('invites')
export class InvitesController {
  constructor(private readonly invitesService: GroupInvitesService) {}

  @Get(':token')
  @SwaggerDoc({
    summary: 'Xem trước nhóm từ liên kết mời (không cần đăng nhập)',
    responseType: InvitePreviewResponseDto,
    params: [TOKEN_PARAM]
  })
  preview(@Param('token') token: string) {
    return this.invitesService.preview(token);
  }

  @Post(':token/accept')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @SwaggerDoc({
    summary: 'Nhận lời mời: deep link → gửi yêu cầu vào nhóm; QR → vào thẳng',
    responseType: AcceptInviteResponseDto,
    params: [TOKEN_PARAM]
  })
  accept(@Param('token') token: string, @CurrentUser() user: UserEntity) {
    return this.invitesService.accept(token, user.id);
  }
}
