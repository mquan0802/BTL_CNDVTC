import { Controller, Get, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { BankRulesService } from './bank-rules.service';
import { BankRuleCatalogItemDto } from './dto/bank-rule.dto';
import { referenceCodePrefixes } from './reference-code';

@ApiTags('bank-rules')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('bank-rules')
export class BankRulesController {
  constructor(private readonly bankRulesService: BankRulesService) {}

  @Get('packages')
  @SwaggerDoc({
    summary: 'Danh mục ngân hàng đang bật cho listener — không chứa regex, máy cache rồi làm whitelist',
    responseType: BankRuleCatalogItemDto,
    isArray: true
  })
  listCatalog() {
    return this.bankRulesService.listCatalog();
  }

  // Endpoint riêng thay vì thêm trường vào /packages: /packages trả mảng, đổi thành object là vỡ app cũ đã cài.
  @Get('ref-code-prefixes')
  @SwaggerDoc({ summary: 'Tiền tố mã tham chiếu máy phải nhận diện — bộ lọc Kotlin dựng mẫu từ danh sách này' })
  listRefCodePrefixes(): { prefixes: string[] } {
    return { prefixes: referenceCodePrefixes() };
  }
}
