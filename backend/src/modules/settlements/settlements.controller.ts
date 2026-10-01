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

  @Post('groups/:id/settlements/requests')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Chủ nợ tạo yêu cầu thanh toán tới một thành viên đang nợ nhóm',
    description:
      'Tạo dòng PENDING. Số tiền bị chặn bởi QT-17; mỗi cặp thành viên chỉ có tối đa một yêu cầu PENDING (QT-18).',
    bodyType: CreateSettlementDto,
    responseType: SettlementResponseDto,
    status: 201,
    params: [GROUP_ID_PARAM]
  })
  async createRequest(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: CreateSettlementDto) {
    return toSettlementResponse(await this.settlementsService.createRequest(membership, dto));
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
