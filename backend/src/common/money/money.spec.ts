import fc from 'fast-check';
import {
  parseMoney,
  formatMoney,
  isValidMoneyString,
  computeShares,
  computeBalances,
  suggestSettlements,
  SplitValidationError,
  type SplitInput
} from './index';

import fixtures from '../../../../contracts/money-fixtures.json';

interface ParseMoneyFixture {
  description: string;
  input: string;
  allowNegative?: boolean;
  isValid: boolean;
  expected?: string;
}

interface ComputeSharesFixture {
  description: string;
  total: string;
  payerId: string;
  input: SplitInput;
  expected: unknown;
}

interface ComputeSharesValidationFixture {
  description: string;
  total: string;
  payerId: string;
  input: SplitInput;
}

interface SuggestSettlementsFixture {
  description: string;
  balances: Record<string, string>;
  expected: unknown;
}

interface MoneyFixtures {
  parseMoney: ParseMoneyFixture[];
  computeShares: ComputeSharesFixture[];
  computeSharesValidationErrors: ComputeSharesValidationFixture[];
  suggestSettlements: SuggestSettlementsFixture[];
}

const typedFixtures = fixtures as unknown as MoneyFixtures;

describe('G0-2 Money Core Utilities (TypeScript)', () => {
  describe('Fixtures Vàng - parseMoney & isValidMoneyString', () => {
    for (const testCase of typedFixtures.parseMoney) {
      it(testCase.description, () => {
        const options = {
          allowNegative: testCase.allowNegative
        };

        const valid = isValidMoneyString(testCase.input, options);

        expect(valid).toBe(testCase.isValid);

        if (testCase.isValid) {
          expect(testCase.expected).toBeDefined();

          expect(formatMoney(parseMoney(testCase.input, options))).toBe(testCase.expected);
        } else {
          expect(() => parseMoney(testCase.input, options)).toThrow();
        }
      });
    }
  });

  describe('Fixtures Vàng - computeShares', () => {
    for (const testCase of typedFixtures.computeShares) {
      it(testCase.description, () => {
        const result = computeShares(testCase.total, testCase.payerId, testCase.input);

        expect(result).toEqual(testCase.expected);
      });
    }

    for (const testCase of typedFixtures.computeSharesValidationErrors) {
      it(testCase.description, () => {
        expect(() => computeShares(testCase.total, testCase.payerId, testCase.input)).toThrow(SplitValidationError);
      });
    }
  });

  describe('Fixtures Vàng - suggestSettlements', () => {
    for (const testCase of typedFixtures.suggestSettlements) {
      it(testCase.description, () => {
        const result = suggestSettlements(testCase.balances);

        expect(result).toEqual(testCase.expected);
      });
    }
  });

  describe('Ca đối chứng đặc tả: Number Precision Limits', () => {
    it('Số vượt quá 2^53 (9007199254740993) giữ nguyên chính xác qua BigInt', () => {
      const hugeString = '9007199254740993';
      const parsedBigInt = parseMoney(hugeString);

      expect(formatMoney(parsedBigInt)).toBe(hugeString);

      const parsedNumber = Number(hugeString);

      expect(parsedNumber.toString()).not.toBe(hugeString);
    });
  });

  describe('Property-Based Testing (fast-check): 1.000 nhóm ngẫu nhiên', () => {
    it('Tổng số dư balances sau khi chia tiền luôn luôn bằng 0', () => {
      fc.assert(
        fc.property(
          fc.integer({
            min: 1000,
            max: 1000000000
          }),
          fc.array(fc.string({ minLength: 1, maxLength: 5 }), {
            minLength: 2,
            maxLength: 6
          }),
          (totalAmount: number, membersRaw: string[]) => {
            const members: string[] = Array.from(new Set(membersRaw));

            if (members.length < 2) {
              return true;
            }

            const totalString = totalAmount.toString();
            const payerId = members[0];

            const shares = computeShares(totalString, payerId, {
              kind: 'EQUAL',
              participants: members
            });

            const paid: Record<string, string> = {
              [payerId]: totalString
            };

            const balances = computeBalances({
              paid,
              owed: shares,
              received: {},
              sent: {}
            });

            let sumBalances = 0n;

            for (const balance of Object.values(balances)) {
              sumBalances += parseMoney(balance, {
                allowNegative: true
              });
            }

            return sumBalances === 0n;
          }
        ),
        {
          numRuns: 1000
        }
      );
    });
  });
});
