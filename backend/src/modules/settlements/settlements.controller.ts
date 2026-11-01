import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { CreateSettlementDto } from './dto/create-settlement.dto';
import { ListSettlementsQueryDto } from './dto/list-settlements-query.dto';
import { SettlementResponseDto, toSettlementResponse } from './dto/settlement-response.dto';
import { SettlementsService } from './settlements.service';

const GROUP_ID_PARAM = {
  name: 'id',
  description: 'UUID của nhóm',
  type: 'string',
  format: 'uuid',
  example: '11111111-1111-4111-8111-111111111111'
};

const SETTLEMENT_ID_PARAM = {
  name: 'id',
  description: 'UUID của thanh toán',
  type: 'string',
  format: 'uuid',
  example: '33333333-3333-4333-8333-333333333333'
};

@ApiTags('settlements')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class SettlementsController {
  constructor(private readonly settlementsService: SettlementsService) {}

  @Post('groups/:id/settlements/manual')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Người trả bấm "Tôi đã chuyển" — tạo thanh toán thủ công chờ người nhận xác nhận',
    description:
      'Tạo dòng AWAITING_CONFIRMATION với người trả là chính mình. Số tiền bị chặn bởi min(nợ ròng của người trả, phần nhóm nợ người nhận) (QT-17).',
    bodyType: CreateSettlementDto,
    responseType: SettlementResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  async createManual(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: CreateSettlementDto) {
    return toSettlementResponse(await this.settlementsService.createManual(membership, dto));
  }

  /*
  ========================================================================================
  [THIẾT KẾ KIẾN TRÚC TƯƠNG LAI: TÍNH NĂNG ĐÒI NỢ RIÊNG (PERSONAL DEBT / P2P REQUEST)]
  ----------------------------------------------------------------------------------------
  Lý do tạm đóng createRequest:
  1. Bản chất khác biệt:
     - Thanh toán nhóm (Settlement): Dùng để cân bằng công nợ chung phát sinh từ các khoản chi (Expense).
       Khi hoàn tất, các khoản chi ACTIVE bị khóa (LOCKED) và balance nhóm về 0.
     - Yêu cầu thanh toán tay (Payment Request): Thực chất là đòi nợ cá nhân (ví dụ: chuyển nhầm tiền,
       vay mượn riêng ngoài nhóm). Khoản này KHÔNG liên quan đến các khoản chi chung của nhóm.
  2. Xung đột logic khi gộp chung vào bảng settlements:
     - Khi B trả theo đề xuất hệ thống thì balance nhóm đã cân bằng (về 0), nhưng yêu cầu thanh toán tay
       vẫn ở trạng thái PENDING.
     - Khi B tiếp tục bấm xác nhận yêu cầu PENDING đó, hệ thống lại trừ tiếp balance nhóm, dẫn đến
       hiện tượng đảo nợ vô lý (A lại nợ ngược B).
     - Ràng buộc QT-17 chặn không cho A đòi B nếu số dư nhóm của B đang = 0 (dù B nợ riêng A).

  Các bản thiết kế đề xuất cho tương lai:
  - Bản thiết kế 1 (Khuyên dùng - Module độc lập `PersonalDebts`):
    + Tách hẳn ra khỏi module Settlements thành một bounded context riêng: `personal_debts`.
    + Bảng: `personal_debts (id, requester_user_id, debtor_user_id, amount, reason, status, created_at)`.
    + Không tác động vào `balances.service` của nhóm và không gọi `expenses.service.lockActiveExpenses`.
    + Người dùng có thể yêu cầu đòi nợ bất kỳ lúc nào với lý do rõ ràng kèm mã QR cá nhân.
  - Bản thiết kế 2 (Mở rộng Settlement với `type`):
    + Thêm cột `type: 'GROUP_SETTLEMENT' | 'PERSONAL_DEBT'` và `note` vào `settlements`.
    + Trong `balances.service`, chỉ tổng hợp các settlement có `type === 'GROUP_SETTLEMENT'`.
    + Khi confirm settlement, chỉ khóa chi phí nếu `type === 'GROUP_SETTLEMENT'`.
    + Bỏ kiểm tra trần QT-17 đối với `PERSONAL_DEBT`.
  ========================================================================================
  */
  // @Post('groups/:id/settlements/requests')
  // @UseGuards(GroupMembershipGuard)
  // @SwaggerDoc({
  //   summary: 'Chủ nợ tạo yêu cầu thanh toán tới một thành viên đang nợ nhóm',
  //   description:
  //     'Tạo dòng PENDING. Số tiền bị chặn bởi QT-17; mỗi cặp thành viên chỉ có tối đa một yêu cầu PENDING (QT-18).',
  //   bodyType: CreateSettlementDto,
  //   responseType: SettlementResponseDto,
  //   status: 201,
  //   params: [GROUP_ID_PARAM]
  // })
  // async createRequest(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: CreateSettlementDto) {
  //   return toSettlementResponse(await this.settlementsService.createRequest(membership, dto));
  // }

  @Post('groups/:id/settlements/pay')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Người trả tự khởi tạo để thanh toán qua QR — tới một chủ nợ trong nhóm',
    description:
      'Tạo dòng PENDING với người trả là chính mình, để sinh mã QR VietQR ngay. Áp dụng cùng ràng buộc với `requests` (QT-17, QT-18).',
    bodyType: CreateSettlementDto,
    responseType: SettlementResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  async createSelfPay(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: CreateSettlementDto) {
    return toSettlementResponse(await this.settlementsService.createSelfPay(membership, dto));
  }

  @Get('groups/:id/settlements')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Danh sách thanh toán của nhóm',
    responseType: SettlementResponseDto,
    isArray: true,
    params: [GROUP_ID_PARAM]
  })
  async list(@CurrentMembership() membership: GroupMemberEntity, @Query() query: ListSettlementsQueryDto) {
    const items = await this.settlementsService.list(membership, query.status);
    return items.map(toSettlementResponse);
  }

  @Get('settlements/:id')
  @SwaggerDoc({
    summary: 'Chi tiết một thanh toán',
    responseType: SettlementResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async get(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return toSettlementResponse(await this.settlementsService.get(id, user.id));
  }

  @Post('settlements/:id/mark-paid')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Người bị yêu cầu bấm "Tôi đã chuyển" — PENDING → AWAITING_CONFIRMATION',
    responseType: SettlementResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async markPaid(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return toSettlementResponse(await this.settlementsService.markPaid(id, user.id));
  }

  @Post('settlements/:id/confirm')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Người nhận bấm "Xác nhận đã nhận" — hoàn tất và khóa mọi khoản chi ACTIVE của nhóm',
    responseType: SettlementResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async confirm(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return toSettlementResponse(await this.settlementsService.confirm(id, user.id));
  }

  @Post('settlements/:id/decline')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Từ chối — người trả từ chối yêu cầu PENDING, hoặc người nhận từ chối khi chưa nhận được tiền',
    responseType: SettlementResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async decline(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return toSettlementResponse(await this.settlementsService.decline(id, user.id));
  }

  @Post('settlements/:id/cancel')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Người tạo hủy thanh toán khi chưa hoàn tất',
    responseType: SettlementResponseDto,
    params: [SETTLEMENT_ID_PARAM]
  })
  async cancel(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return toSettlementResponse(await this.settlementsService.cancel(id, user.id));
  }
}
