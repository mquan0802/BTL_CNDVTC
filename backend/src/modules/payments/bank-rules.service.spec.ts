import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { CREDIT_PATTERN, creditText, DEBIT_PATTERN, debitText } from 'src/test-support/bank-samples';
import { BankRulesService } from './bank-rules.service';
import { CreateBankRuleDto } from './dto/bank-rule.dto';
import { BankRuleEntity } from './entities/bank-rule.entity';

const DTO: CreateBankRuleDto = {
  code: 'MB_PUSH',
  label: 'MB Bank (app)',
  bankCode: 'MB',
  channel: 'PUSH',
  packageName: 'com.mbmobile',
  creditAmountPattern: CREDIT_PATTERN,
  debitAmountPattern: DEBIT_PATTERN,
  sampleText: creditText(),
  debitSampleText: debitText()
};

function build() {
  const repo = {
    find: jest.fn(),
    findOne: jest.fn(),
    count: jest.fn().mockResolvedValue(0),
    create: jest.fn((v: Partial<BankRuleEntity>) => Object.assign(new BankRuleEntity(), v)),
    save: jest.fn((e: BankRuleEntity) => Promise.resolve(e))
  };
  return { repo, service: new BankRulesService(repo as unknown as Repository<BankRuleEntity>) };
}

const stored = () => Object.assign(new BankRuleEntity(), { id: 'rule-1', ...DTO, enabled: true });

describe('BankRulesService', () => {
  it('tạo quy tắc hợp lệ: lưu, mặc định đang bật', async () => {
    const { repo, service } = build();

    const saved = await service.create(DTO);

    expect(saved).toMatchObject({ code: 'MB_PUSH', packageName: 'com.mbmobile', enabled: true });
    expect(repo.save).toHaveBeenCalledTimes(1);
  });

  it('regex không khớp văn bản mẫu → 400 BANK_RULE_INVALID kèm danh sách lỗi, KHÔNG lưu', async () => {
    const { repo, service } = build();

    await expect(service.create({ ...DTO, creditAmountPattern: String.raw`\+([\d.,]+)\s*USD` })).rejects.toMatchObject({
      errorCode: 'BANK_RULE_INVALID',
      details: { errors: ['Mẫu tiền vào: không khớp văn bản mẫu'] }
    });
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('mã trùng → 409 BANK_RULE_CODE_EXISTS', async () => {
    const { repo, service } = build();
    repo.count.mockResolvedValue(1);

    await expect(service.create(DTO)).rejects.toMatchObject({ errorCode: 'BANK_RULE_CODE_EXISTS' });
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('sửa riêng mẫu tiền vào thành bản lỏng tay → kiểm chéo với văn bản mẫu tiền ra CŨ chặn lại', async () => {
    const { repo, service } = build();
    repo.findOne.mockResolvedValue(stored());

    await expect(service.update('rule-1', { creditAmountPattern: String.raw`([\d.,]+)\s*VND` })).rejects.toMatchObject({
      errorCode: 'BANK_RULE_INVALID'
    });
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('sửa quy tắc không tồn tại → 404', async () => {
    const { repo, service } = build();
    repo.findOne.mockResolvedValue(null);

    await expect(service.update('khong-co', { label: 'x' })).rejects.toBeInstanceOf(NotFoundException);
  });

  it('danh mục cho điện thoại chỉ có code, label, channel, packageName — không lộ regex (Mục 2.1.1)', async () => {
    const { repo, service } = build();
    repo.find.mockResolvedValue([stored()]);

    expect(await service.listCatalog()).toEqual([
      { code: 'MB_PUSH', label: 'MB Bank (app)', channel: 'PUSH', packageName: 'com.mbmobile' }
    ]);
    expect(repo.find).toHaveBeenCalledWith({ where: { enabled: true }, order: { code: 'ASC' } });
  });

  it('"Thử ngay": trả số tiền bắt được, không lưu', () => {
    const { repo, service } = build();

    expect(service.dryRun(DTO)).toEqual({ creditAmount: '2000', debitAmount: '2000', refCode: 'BTL7K3M4X' });
    expect(repo.save).not.toHaveBeenCalled();
  });
});
