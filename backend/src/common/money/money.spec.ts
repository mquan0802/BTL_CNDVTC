import fc from 'fast-check';
import {
  parseMoney,
  formatMoney,
  isValidMoneyString,
  computeShares,
  computeBalances,
  suggestSettlements,
  SplitValidationError,
  SplitInput,
} from './index';

// Import trực tiếp file json nhờ resolveJsonModule
import fixtures from '../../../../contracts/money-fixtures.json';

describe('G0-2 Money Core Utilities (TypeScript)', () => {

  describe('Fixtures Vàng - parseMoney & isValidMoneyString', () => {
    for (const testCase of fixtures.parseMoney) {
      it(testCase.description, () => {
        const opts = { allowNegative: (testCase as any).allowNegative };
        const valid = isValidMoneyString(testCase.input, opts);
        expect(valid).toBe(testCase.isValid);

        if (testCase.isValid) {
          expect(formatMoney(parseMoney(testCase.input, opts))).toBe((testCase as any).expected);
        } else {
          expect(() => parseMoney(testCase.input, opts)).toThrow();
        }
      });
    }
  });

  describe('Fixtures Vàng - computeShares', () => {
    for (const testCase of fixtures.computeShares) {
      it(testCase.description, () => {
        const res = computeShares(testCase.total, testCase.payerId, testCase.input as SplitInput);
        expect(res).toEqual(testCase.expected);
      });
    }

    for (const testCase of fixtures.computeSharesValidationErrors) {
      it(testCase.description, () => {
        expect(() =>
          computeShares(testCase.total, testCase.payerId, testCase.input as SplitInput)
        ).toThrow(SplitValidationError);
      });
    }
  });

  describe('Fixtures Vàng - suggestSettlements', () => {
    for (const testCase of fixtures.suggestSettlements) {
      it(testCase.description, () => {
        const res = suggestSettlements(testCase.balances);
        expect(res).toEqual(testCase.expected);
      });
    }
  });

  describe('Ca đối chứng đặc tả: Number Precision Limits', () => {
    it('Số vượt quá 2^53 (9007199254740993) giữ nguyên chính xác qua BigInt', () => {
      const hugeStr = '9007199254740993';
      const parsedBigInt = parseMoney(hugeStr);
      expect(formatMoney(parsedBigInt)).toBe(hugeStr);

      const parsedNumber = Number(hugeStr);
      expect(parsedNumber.toString()).not.toBe(hugeStr);
    });
  });

  describe('Property-Based Testing (fast-check): 1.000 nhóm ngẫu nhiên', () => {
    it('Tổng số dư balances sau khi chia tiền luôn luôn bằng 0', () => {
      fc.assert(
        fc.property(
          fc.integer({ min: 1000, max: 1000000000 }),
          fc.array(fc.string({ minLength: 1, maxLength: 5 }), { minLength: 2, maxLength: 6 }),
          (totalAmount: number, membersRaw: string[]) => {
            const members: string[] = Array.from(new Set(membersRaw));
            if (members.length < 2) return true;

            const totalStr = totalAmount.toString();
            const payerId: string = members[0];

            const shares = computeShares(totalStr, payerId, {
              kind: 'EQUAL',
              participants: members,
            });

            const paid: Record<string, string> = { [payerId]: totalStr };
            const balances = computeBalances({
              paid,
              owed: shares,
              received: {},
              sent: {},
            });

            let sumBalances = 0n;
            for (const bStr of Object.values(balances)) {
              sumBalances += parseMoney(bStr, { allowNegative: true });
            }

            return sumBalances === 0n;
          }
        ),
        { numRuns: 1000 }
      );
    });
  });
});