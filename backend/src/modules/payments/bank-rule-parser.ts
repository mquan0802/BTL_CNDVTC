import { REFERENCE_CODE_PATTERN } from './reference-code';

export type MoneyDirection = 'CREDIT' | 'DEBIT';

/** Phần của `bank_rules` mà parser cần — nhận làm tham số để hàm thuần, test không cần DB. */
export interface AmountPatterns {
  creditAmountPattern: string;
  debitAmountPattern: string | null;
}

export interface ParsedNotification {
  direction: MoneyDirection;
  amount: bigint;
  refCode: string;
}

/** Mã tham chiếu đầu tiên, ở bất kỳ vị trí nào (Phụ lục C: ngân hàng chèn thêm tên người gửi). */
export function findReferenceCode(text: string): string | null {
  return REFERENCE_CODE_PATTERN.exec(text)?.[0] ?? null;
}

/**
 * Áp một pattern, lấy nhóm bắt đầu tiên, xoá `.` `,` khoảng trắng rồi đọc thành số nguyên
 * dương. VND không có phần lẻ nên xoá sạch dấu phân cách đúng với mọi ngân hàng (Mục 2.1).
 * Không khớp, không ra số, hoặc ra 0 → null.
 *
 * ponytail: RegExp thường, có thể backtrack thảm hoạ với pattern độc (ReDoS). Chấp nhận vì
 * admin là vai trò tin cậy và bộ kiểm lúc lưu đã chạy pattern trên mẫu thật (Mục 2.1.8).
 * Đường nâng cấp nếu admin không còn tin cậy: thay bằng RE2 (không backtracking).
 */
export function captureAmount(pattern: string, text: string): bigint | null {
  const captured = new RegExp(pattern).exec(text)?.[1];
  if (captured === undefined) return null;
  const digits = captured.replace(/[.,\s]/g, '');
  if (!/^\d+$/.test(digits)) return null;
  const amount = BigInt(digits);
  return amount > 0n ? amount : null;
}

/**
 * Mục 4.4 + 9.2: thử lần lượt từng quy tắc đang bật CỦA ĐÚNG GÓI ĐÓ — tiền vào trước, rồi tiền
 * ra. Không thử quy tắc của gói khác: khớp nhầm thì moi ra số dư thay vì số giao dịch và ghi
 * thẳng vào sổ (Mục 10.2). Không parse được → null, để người xử lý chứ không đoán.
 */
export function parseBankNotification(rawText: string, rules: readonly AmountPatterns[]): ParsedNotification | null {
  const refCode = findReferenceCode(rawText);
  if (refCode === null) return null;

  for (const rule of rules) {
    const credit = captureAmount(rule.creditAmountPattern, rawText);
    if (credit !== null) return { direction: 'CREDIT', amount: credit, refCode };

    const debit = rule.debitAmountPattern ? captureAmount(rule.debitAmountPattern, rawText) : null;
    if (debit !== null) return { direction: 'DEBIT', amount: debit, refCode };
  }
  return null;
}
