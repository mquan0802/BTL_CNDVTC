import { Body, Controller, Get, HttpCode, HttpStatus, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from 'src/modules/admin/guards/admin.guard';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { VIETQR_BANKS } from 'src/modules/users/constants/vietqr-banks.constant';
import { BankNotificationsService } from './bank-notifications.service';
import { BankRulesService } from './bank-rules.service';
import {
  BankEventFailureItemDto,
  CreateBankRuleDto,
  DryRunBankRuleDto,
  DryRunResultDto,
  UpdateBankRuleDto
} from './dto/bank-rule.dto';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/bank-rules')
export class AdminBankRulesController {
  constructor(
    private readonly bankRulesService: BankRulesService,
    private readonly bankNotificationsService: BankNotificationsService
  ) {}

  @Get()
  @SwaggerDoc({ summary: 'Mọi quy tắc ngân hàng, kể cả đang tắt, kèm số sự kiện chưa đọc được (admin)' })
  async listAll() {
    const [rules, failures] = await Promise.all([
      this.bankRulesService.listAll(),
      this.bankNotificationsService.countPendingParseFailuresByPackage()
    ]);
    return rules.map((rule) => ({ ...rule, pendingFailures: failures.get(rule.packageName) ?? 0 }));
  }

  /** Đủ danh sách VietQR để admin gắn ngân hàng cho quy tắc — `/users/banks` chỉ còn ngân hàng đã cấu hình. */
  @Get('vietqr-banks')
  @SwaggerDoc({ summary: 'Mọi ngân hàng VietQR, để chọn ngân hàng cho quy tắc (admin)' })
  vietQrBanks() {
    return VIETQR_BANKS;
  }

  @Post('dry-run')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Nút "Thử ngay": chạy đủ bước kiểm, trả số tiền bắt được, không lưu (admin)',
    bodyType: DryRunBankRuleDto,
    responseType: DryRunResultDto
  })
  dryRun(@Body() dto: DryRunBankRuleDto) {
    return this.bankRulesService.dryRun(dto);
  }

  @Post()
  @SwaggerDoc({
    summary: 'Thêm quy tắc ngân hàng — không sửa mã, không phát hành lại app (admin)',
    bodyType: CreateBankRuleDto,
    status: 201
  })
  create(@Body() dto: CreateBankRuleDto) {
    return this.bankRulesService.create(dto);
  }

  @Patch(':id')
  @SwaggerDoc({
    summary: 'Sửa quy tắc — code không sửa được, chạy lại đủ bước kiểm (admin)',
    bodyType: UpdateBankRuleDto
  })
  update(@Param('id') id: string, @Body() dto: UpdateBankRuleDto) {
    return this.bankRulesService.update(id, dto);
  }

  @Get(':id/failures')
  @SwaggerDoc({
    summary: 'Sự kiện chưa parse được của gói này, kèm văn bản thật (admin)',
    responseType: BankEventFailureItemDto,
    isArray: true
  })
  async failures(@Param('id') id: string): Promise<BankEventFailureItemDto[]> {
    const rule = await this.bankRulesService.findById(id);
    const events = await this.bankNotificationsService.findPendingParseFailures(rule.packageName);
    return events.map((e) => ({
      id: e.id,
      receivedAt: e.receivedAt,
      refCode: e.refCode,
      rawText: e.rawPayload.rawText ?? null
    }));
  }

  @Post(':id/reprocess')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({ summary: 'Xử lý lại mọi sự kiện chưa parse được của gói này bằng quy tắc hiện tại (admin)' })
  async reprocess(@Param('id') id: string) {
    const rule = await this.bankRulesService.findById(id);
    return this.bankNotificationsService.reprocessParseFailures(rule.packageName);
  }
}
