import { captureAmount, findReferenceCode } from './bank-rule-parser';
import { referenceCodePrefixes } from './reference-code';

const prefixHint = () => referenceCodePrefixes().join(' hoặc ');

/** Chặn rẻ tiền cho ReDoS (Mục 2.1.8) — cùng giới hạn ở DTO. */
export const MAX_PATTERN_LENGTH = 500;

export interface BankRuleDraft {
  creditAmountPattern: string;
  debitAmountPattern: string | null;
  sampleText: string;
  debitSampleText: string | null;
}

/** Kết quả nút "Thử ngay" (Mục 5): số tiền bắt được trên chính văn bản mẫu. */
export interface DryRunResult {
  creditAmount: string;
  debitAmount: string | null;
  refCode: string;
}

/**
 * Sáu bước kiểm lúc lưu (Mục 2.1.3). Trả MỌI lỗi một lượt để màn quản trị hiện hết, không bắt
 * admin sửa từng lỗi một. Không có cách nào lưu được một quy tắc chết rồi tới lúc có tiền về
 * mới phát hiện.
 */
export function validateBankRule(d: BankRuleDraft): { errors: string[]; result: DryRunResult | null } {
  const errors: string[] = [];

  const refCode = findReferenceCode(d.sampleText);
  if (refCode === null) errors.push(`Văn bản mẫu tiền vào phải chứa một mã tham chiếu (${prefixHint()} + 6 ký tự)`);
  const credit = checkPattern('Mẫu tiền vào', d.creditAmountPattern, d.sampleText, errors);

  let debit: bigint | null = null;
  if (d.debitAmountPattern) {
    if (!d.debitSampleText) {
      errors.push('Có mẫu tiền ra thì bắt buộc có văn bản mẫu tiền ra');
    } else {
      if (findReferenceCode(d.debitSampleText) === null) {
        errors.push(`Văn bản mẫu tiền ra phải chứa một mã tham chiếu (${prefixHint()} + 6 ký tự)`);
      }
      debit = checkPattern('Mẫu tiền ra', d.debitAmountPattern, d.debitSampleText, errors);
    }
  }

  // Bước 6 — kiểm chéo. Chặn đúng tai nạn nguy hiểm nhất: mẫu tiền vào viết lỏng tay khớp cả
  // thông báo TRỪ tiền, và máy người trả tự hoàn tất món nợ của chính mình.
  if (d.debitSampleText && matches(d.creditAmountPattern, d.debitSampleText)) {
    errors.push('Mẫu tiền vào khớp cả văn bản mẫu tiền ra — phải đòi dấu hiệu ghi có (ví dụ dấu +)');
  }
  if (d.debitAmountPattern && matches(d.debitAmountPattern, d.sampleText)) {
    errors.push('Mẫu tiền ra khớp cả văn bản mẫu tiền vào');
  }

  if (errors.length > 0) return { errors, result: null };
  return {
    errors,
    result: { creditAmount: credit.toString(), debitAmount: debit === null ? null : debit.toString(), refCode }
  };
}

/** Bước 1–3 cho một pattern trên văn bản mẫu của nó. Ghi lỗi vào `errors`, trả số bắt được hoặc null. */
function checkPattern(label: string, pattern: string, sample: string, errors: string[]): bigint | null {
  if (pattern.length > MAX_PATTERN_LENGTH) {
    errors.push(`${label}: dài quá ${MAX_PATTERN_LENGTH} ký tự`);
    return null;
  }
  try {
    new RegExp(pattern);
  } catch {
    errors.push(`${label}: không phải biểu thức chính quy hợp lệ`);
    return null;
  }
  if (captureGroupCount(pattern) !== 1) {
    errors.push(`${label}: phải có đúng một nhóm bắt ( )`);
    return null;
  }
  if (!new RegExp(pattern).test(sample)) {
    errors.push(`${label}: không khớp văn bản mẫu`);
    return null;
  }
  const amount = captureAmount(pattern, sample);
  if (amount === null) errors.push(`${label}: phần bắt được không ra số nguyên dương`);
  return amount;
}

/** `pattern|` luôn khớp chuỗi rỗng, nên độ dài mảng kết quả trừ 1 là số nhóm bắt. */
function captureGroupCount(pattern: string): number {
  return new RegExp(`${pattern}|`).exec('').length - 1;
}

function matches(pattern: string, text: string): boolean {
  try {
    return new RegExp(pattern).test(text);
  } catch {
    return false;
  }
}
