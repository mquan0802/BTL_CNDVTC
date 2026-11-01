import { Controller, Get, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { BankRulesService } from './bank-rules.service';
import { BankRuleCatalogItemDto } from './dto/bank-rule.dto';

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
}
