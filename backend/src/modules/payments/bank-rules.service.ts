import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { DryRunResult, validateBankRule } from './bank-rule-validator';
import { PaymentErrorCode } from './constants/payment-error-code.constant';
import { BankRuleCatalogItemDto, CreateBankRuleDto, DryRunBankRuleDto, UpdateBankRuleDto } from './dto/bank-rule.dto';
import { BankRuleEntity } from './entities/bank-rule.entity';

/** Bốn trường mà bộ kiểm cần — DTO tạo, DTO thử, và entity đã gộp đều thoả. */
type RuleDraftLike = Pick<BankRuleEntity, 'creditAmountPattern' | 'sampleText'> & {
  debitAmountPattern?: string | null;
  debitSampleText?: string | null;
};

/** Cấu hình ngân hàng (spec cổng lắng nghe, Mục 2.1 và 5). Không có thao tác xoá — tắt `enabled`. */
@Injectable()
export class BankRulesService {
  constructor(@InjectRepository(BankRuleEntity) private readonly bankRuleRepo: Repository<BankRuleEntity>) {}

  /** `GET /bank-rules/packages` — danh mục cho máy làm whitelist và gom theo kênh (Mục 9.4). */
  async listCatalog(): Promise<BankRuleCatalogItemDto[]> {
    const rules = await this.bankRuleRepo.find({ where: { enabled: true }, order: { code: 'ASC' } });
    return rules.map((r) => ({ code: r.code, label: r.label, channel: r.channel, packageName: r.packageName }));
  }

  /** Màn quản trị — hiện cả dòng đang tắt để bật lại được. */
  listAll(): Promise<BankRuleEntity[]> {
    return this.bankRuleRepo.find({ order: { code: 'ASC' } });
  }

  async findById(id: string): Promise<BankRuleEntity> {
    const rule = await this.bankRuleRepo.findOne({ where: { id } });
    if (!rule) throw new NotFoundException('Không tìm thấy quy tắc ngân hàng');
    return rule;
  }

  /** Nút "Thử ngay" (Mục 5): chạy đủ bước kiểm, trả số tiền bắt được, không lưu gì. */
  dryRun(dto: DryRunBankRuleDto): DryRunResult {
    return this.validated(dto);
  }

  async create(dto: CreateBankRuleDto): Promise<BankRuleEntity> {
    this.validated(dto);
    if ((await this.bankRuleRepo.count({ where: { code: dto.code } })) > 0) {
      throw new BusinessException(PaymentErrorCode.BANK_RULE_CODE_EXISTS, 'Mã quy tắc đã tồn tại', HttpStatus.CONFLICT);
    }
    return this.bankRuleRepo.save(
      this.bankRuleRepo.create({
        code: dto.code,
        label: dto.label,
        bankCode: dto.bankCode,
        channel: dto.channel,
        packageName: dto.packageName,
        creditAmountPattern: dto.creditAmountPattern,
        debitAmountPattern: dto.debitAmountPattern ?? null,
        sampleText: dto.sampleText,
        debitSampleText: dto.debitSampleText ?? null,
        enabled: dto.enabled ?? true
      })
    );
  }

  /**
   * Kiểm lại trên bản ĐÃ GỘP: sửa riêng mẫu tiền vào cũng phải qua kiểm chéo với văn bản mẫu tiền
   * ra đang lưu, nếu không thì một lần sửa lẻ là lọt đúng tai nạn bước 6 chặn.
   */
  async update(id: string, dto: UpdateBankRuleDto): Promise<BankRuleEntity> {
    const rule = await this.findById(id);
    Object.assign(rule, dto);
    this.validated(rule);
    return this.bankRuleRepo.save(rule);
  }

  private validated(draft: RuleDraftLike): DryRunResult {
    const { errors, result } = validateBankRule({
      creditAmountPattern: draft.creditAmountPattern,
      debitAmountPattern: draft.debitAmountPattern ?? null,
      sampleText: draft.sampleText,
      debitSampleText: draft.debitSampleText ?? null
    });
    if (errors.length > 0) {
      throw new BusinessException(
        PaymentErrorCode.BANK_RULE_INVALID,
        'Quy tắc ngân hàng không hợp lệ',
        HttpStatus.BAD_REQUEST,
        { errors }
      );
    }
    return result;
  }
}
