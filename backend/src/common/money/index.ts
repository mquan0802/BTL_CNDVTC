export type MoneyString = string;

export class SplitValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'SplitValidationError';
  }
}

/**
 * Kiểm tra tính hợp lệ của chuỗi MoneyString (Mục 6.6)
 */
export function isValidMoneyString(raw: string, opts?: { allowNegative?: boolean }): boolean {
  if (typeof raw !== 'string') return false;
  if (raw === '' || raw === '-0') return false;

  const allowNegative = opts?.allowNegative ?? false;
  let pattern: RegExp;

  if (allowNegative) {
    // Cho phép số 0 hoặc số nguyên dương/âm không có số 0 thừa đầu
    pattern = /^(0|-?[1-9]\d*)$/;
  } else {
    // Chỉ cho phép 0 hoặc số nguyên dương không có số 0 thừa đầu
    pattern = /^(0|[1-9]\d*)$/;
  }

  return pattern.test(raw);
}

/**
 * Xác thực và parse chuỗi sang BigInt. Ném lỗi nếu không hợp lệ.
 */
export function parseMoney(raw: string, opts?: { allowNegative?: boolean }): bigint {
  if (!isValidMoneyString(raw, opts)) {
    throw new Error(`Chuỗi tiền không chuẩn hóa hoặc không hợp lệ: "${raw}"`);
  }
  return BigInt(raw);
}

/**
 * Formatting BigInt về MoneyString
 */
export function formatMoney(value: bigint): MoneyString {
  return value.toString();
}

export type SplitInput =
  | { kind: 'EQUAL'; participants: string[] }
  | { kind: 'EXACT'; amounts: Record<string, MoneyString> }
  | { kind: 'PERCENTAGE'; percents: Record<string, number> }
  | { kind: 'SHARES'; shares: Record<string, number> };

/**
 * QT-04: Phần dư chia dư khi chia nguyên được cộng vào payerId. Khi payerId không nằm
 * trong danh sách chia (trả hộ), payerId không có phần chia nào — dồn phần dư cho
 * người **đầu tiên** trong danh sách chia (cố định theo thứ tự dữ liệu gửi lên, không
 * phải ngẫu nhiên, để cùng một yêu cầu luôn cho cùng một kết quả). Người nhận trong
 * trường hợp này là ai đó không hề trả tiền, nên giao diện hiển thị khoản chi **phải**
 * chú thích rõ khoản 1 đồng chênh lệch này để tránh gây hiểu lầm.
 */
function applyRemainder(result: Record<string, bigint>, payerId: string, remainder: bigint): void {
  if (remainder === 0n) return;
  const recipient = payerId in result ? payerId : Object.keys(result)[0];
  result[recipient] = (result[recipient] ?? 0n) + remainder;
}

/**
 * Tính phần chia cho từng thành viên.
 */
export function computeShares(totalStr: MoneyString, payerId: string, input: SplitInput): Record<string, MoneyString> {
  const total = parseMoney(totalStr);
  if (total < 0n) {
    throw new SplitValidationError('Tổng số tiền không được âm');
  }

  const result: Record<string, bigint> = {};

  switch (input.kind) {
    case 'EQUAL': {
      const participants = input.participants;
      if (!participants || participants.length === 0) {
        throw new SplitValidationError('Danh sách người tham gia không được rỗng');
      }
      const count = BigInt(participants.length);
      const baseShare = total / count;
      const remainder = total % count;

      for (const p of participants) {
        result[p] = baseShare;
      }

      applyRemainder(result, payerId, remainder);
      break;
    }

    case 'EXACT': {
      let sum = 0n;
      for (const [p, amtStr] of Object.entries(input.amounts)) {
        const amt = parseMoney(amtStr);
        if (amt < 0n) throw new SplitValidationError(`Số tiền của ${p} không được âm`);
        result[p] = amt;
        sum += amt;
      }
      if (sum !== total) {
        throw new SplitValidationError(`Tổng các phần chia (${sum}) không bằng tổng tiền (${total})`);
      }
      break;
    }

    case 'PERCENTAGE': {
      let totalPercent = 0;
      for (const [p, pct] of Object.entries(input.percents)) {
        if (pct < 0) throw new SplitValidationError(`Phần trăm của ${p} không được âm`);
        totalPercent += pct;
      }

      // Làm tròn 4 chữ số thập phân để so sánh 100%
      if (Math.abs(totalPercent - 100) > 0.0001) {
        throw new SplitValidationError(`Tổng phần trăm phải đúng bằng 100% (hiện tại: ${totalPercent}%)`);
      }

      let allocated = 0n;
      const keys = Object.keys(input.percents);

      for (const p of keys) {
        const pct = input.percents[p];
        // Tính dựa trên tỷ lệ integer chính xác
        const share = (total * BigInt(Math.round(pct * 10000))) / 1000000n;
        result[p] = share;
        allocated += share;
      }

      const remainder = total - allocated;
      applyRemainder(result, payerId, remainder);
      break;
    }

    case 'SHARES': {
      let totalShares = 0;
      for (const [p, s] of Object.entries(input.shares)) {
        if (s <= 0 || !Number.isInteger(s)) {
          throw new SplitValidationError(`Số suất của ${p} phải là số nguyên dương`);
        }
        totalShares += s;
      }

      if (totalShares === 0) {
        throw new SplitValidationError('Tổng số suất phải lớn hơn 0');
      }

      const totalSharesBig = BigInt(totalShares);
      let allocated = 0n;

      for (const [p, s] of Object.entries(input.shares)) {
        const share = (total * BigInt(s)) / totalSharesBig;
        result[p] = share;
        allocated += share;
      }

      const remainder = total - allocated;
      applyRemainder(result, payerId, remainder);
      break;
    }
  }

  const finalResult: Record<string, MoneyString> = {};
  for (const [k, v] of Object.entries(result)) {
    finalResult[k] = formatMoney(v);
  }
  return finalResult;
}

export interface BalanceInputs {
  paid: Record<string, MoneyString>;
  owed: Record<string, MoneyString>;
  received: Record<string, MoneyString>;
  sent: Record<string, MoneyString>;
}

/**
 * Compute balances cho nhóm.
 * Balance = (paid + sent) - (owed + received)
 * Số dư dương nghĩa là nhóm đang nợ người đó.
 */
export function computeBalances(inputs: BalanceInputs): Record<string, MoneyString> {
  const members = new Set([
    ...Object.keys(inputs.paid),
    ...Object.keys(inputs.owed),
    ...Object.keys(inputs.received),
    ...Object.keys(inputs.sent)
  ]);

  const balances: Record<string, MoneyString> = {};

  for (const m of members) {
    const paid = parseMoney(inputs.paid[m] || '0');
    const owed = parseMoney(inputs.owed[m] || '0');
    const received = parseMoney(inputs.received[m] || '0');
    const sent = parseMoney(inputs.sent[m] || '0');

    const bal = paid + sent - (owed + received);
    balances[m] = formatMoney(bal);
  }

  return balances;
}

export interface SettlementSuggestion {
  fromMemberId: string;
  toMemberId: string;
  amount: MoneyString;
}

/**
 * Thuật toán tham lam đề xuất thanh toán (Mục 6.5).
 * Tối ưu netting sinh tối đa n-1 giao dịch.
 */
export function suggestSettlements(balances: Record<string, MoneyString>): SettlementSuggestion[] {
  const debtors: { id: string; amount: bigint }[] = [];
  const creditors: { id: string; amount: bigint }[] = [];

  for (const [id, balStr] of Object.entries(balances)) {
    const bal = parseMoney(balStr, { allowNegative: true });
    if (bal < 0n) {
      debtors.push({ id, amount: -bal }); // Chuyển thành số dương nợ
    } else if (bal > 0n) {
      creditors.push({ id, amount: bal });
    }
  }

  // Sắp xếp giảm dần số tiền để tham lam tối ưu
  debtors.sort((a, b) => (b.amount > a.amount ? 1 : b.amount < a.amount ? -1 : 0));
  creditors.sort((a, b) => (b.amount > a.amount ? 1 : b.amount < a.amount ? -1 : 0));

  const suggestions: SettlementSuggestion[] = [];
  let i = 0;
  let j = 0;

  while (i < debtors.length && j < creditors.length) {
    const debtor = debtors[i];
    const creditor = creditors[j];

    const settleAmount = debtor.amount < creditor.amount ? debtor.amount : creditor.amount;

    if (settleAmount > 0n) {
      suggestions.push({
        fromMemberId: debtor.id,
        toMemberId: creditor.id,
        amount: formatMoney(settleAmount)
      });
    }

    debtor.amount -= settleAmount;
    creditor.amount -= settleAmount;

    if (debtor.amount === 0n) i++;
    if (creditor.amount === 0n) j++;
  }

  return suggestions;
}
