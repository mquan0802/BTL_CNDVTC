import { CREDIT_PATTERN, creditText, DEBIT_PATTERN, debitText } from 'src/test-support/bank-samples';
import { BankRuleDraft, validateBankRule } from './bank-rule-validator';

const VALID: BankRuleDraft = {
  creditAmountPattern: CREDIT_PATTERN,
  debitAmountPattern: DEBIT_PATTERN,
  sampleText: creditText(),
  debitSampleText: debitText()
};

describe('validateBankRule — sáu bước kiểm lúc lưu (Mục 2.1.3)', () => {
  it('quy tắc MB hợp lệ: không lỗi, trả số tiền bắt được từ cả hai mẫu', () => {
    expect(validateBankRule(VALID)).toEqual({
      errors: [],
      result: { creditAmount: '2000', debitAmount: '2000', refCode: 'BTL7K3M4X' }
    });
  });

  it('chưa có mẫu tiền ra vẫn hợp lệ — dòng đó chỉ phục vụ trục B', () => {
    expect(validateBankRule({ ...VALID, debitAmountPattern: null, debitSampleText: null }).result).toEqual({
      creditAmount: '2000',
      debitAmount: null,
      refCode: 'BTL7K3M4X'
    });
  });

  it.each<[string, Partial<BankRuleDraft>, string]>([
    ['regex hỏng', { creditAmountPattern: String.raw`\+([\d.,]+` }, 'không phải biểu thức chính quy hợp lệ'],
    ['không có nhóm bắt', { creditAmountPattern: String.raw`\+[\d.,]+\s*VND` }, 'đúng một nhóm bắt'],
    ['hai nhóm bắt', { creditAmountPattern: String.raw`(\+)([\d.,]+)\s*VND` }, 'đúng một nhóm bắt'],
    ['không khớp mẫu', { creditAmountPattern: String.raw`\+([\d.,]+)\s*USD` }, 'không khớp văn bản mẫu'],
    ['bắt ra không phải số', { creditAmountPattern: String.raw`ND: (\w+)` }, 'không ra số nguyên dương'],
    ['mẫu thiếu mã tham chiếu', { sampleText: creditText('chuyen tien') }, 'mã tham chiếu'],
    ['có mẫu tiền ra mà thiếu văn bản mẫu tiền ra', { debitSampleText: null }, 'bắt buộc có văn bản mẫu tiền ra'],
    ['pattern dài quá 500 ký tự', { creditAmountPattern: `${CREDIT_PATTERN}${'x?'.repeat(250)}` }, 'dài quá 500']
  ])('%s → lỗi, không có kết quả', (_, patch, message) => {
    const { errors, result } = validateBankRule({ ...VALID, ...patch });
    expect(result).toBeNull();
    expect(errors.join(' | ')).toContain(message);
  });

  it('bước 6 — mẫu tiền vào viết lỏng tay (quên dấu +) khớp cả thông báo trừ tiền thì bị chặn', () => {
    const { errors } = validateBankRule({ ...VALID, creditAmountPattern: String.raw`([\d.,]+)\s*VND` });
    expect(errors.join(' | ')).toContain('Mẫu tiền vào khớp cả văn bản mẫu tiền ra');
  });

  it('bước 6 chiều ngược lại — mẫu tiền ra khớp văn bản mẫu tiền vào', () => {
    const { errors } = validateBankRule({ ...VALID, debitAmountPattern: String.raw`GD: .([\d.,]+)\s*VND` });
    expect(errors.join(' | ')).toContain('Mẫu tiền ra khớp cả văn bản mẫu tiền vào');
  });
});
