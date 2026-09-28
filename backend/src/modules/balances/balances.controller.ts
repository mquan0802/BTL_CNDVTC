import { Controller, Get, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { BalancesService } from './balances.service';
import { GroupBalancesResponseDto, SettlementSuggestionsResponseDto } from './dto/balances.dto';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

@ApiTags('balances')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class BalancesController {
  constructor(private readonly balancesService: BalancesService) {}

  @Get('groups/:id/balances')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Lấy số dư chi tiết của các thành viên trong nhóm',
    description:
      'Số dư được tính lại hàm thuần từ dữ liệu gốc (khoản chi chưa xóa + thanh toán đã hoàn tất) mỗi khi gọi (có cache 30s). QT-02: tổng `sumCheck` luôn bằng 0. historicalOnly=true: người dùng đã rời nhóm nhưng còn lịch sử.',
    responseType: GroupBalancesResponseDto,
    params: [GROUP_ID_PARAM]
  })
  getBalances(@CurrentMembership() membership: GroupMemberEntity) {
    return this.balancesService.getBalancesDetailed(membership.groupId);
  }

  @Get('groups/:id/settlements/suggestions')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Gợi ý thanh toán tối ưu (thuật toán Debt Simplification)',
    description:
      'Tính lại mỗi lần — KHÔNG lưu vào DB. Thuật toán tham lam Mục 6.5: netting tối đa n-1 giao dịch. Balance âm = người trả (from), dương = người nhận (to).',
    responseType: SettlementSuggestionsResponseDto,
    params: [GROUP_ID_PARAM]
  })
  getSettlementSuggestions(@CurrentMembership() membership: GroupMemberEntity) {
    return this.balancesService.getSettlementSuggestions(membership.groupId);
  }
}
