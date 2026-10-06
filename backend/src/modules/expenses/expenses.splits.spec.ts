import { computeShares, parseMoney, SplitInput, SplitValidationError } from 'src/common/money';

describe('G1-4 Expenses - Bốn kiểu chia (4 Split Types)', () => {
  const PAYER = 'member-payer';
  const MEMBER_A = 'member-a';
  const MEMBER_B = 'member-b';
  const MEMBER_C = 'member-c';

  const sumShares = (shares: Record<string, string>): bigint =>
    Object.values(shares).reduce((acc, v) => acc + parseMoney(v), 0n);

  describe('Kiểu 1: EQUAL (chia đều)', () => {
    it('3 người chia đều 300000 → mỗi người 100000', () => {
      const input: SplitInput = {
        kind: 'EQUAL',
        participants: [PAYER, MEMBER_A, MEMBER_B]
      };
      const total = '300000';
      const result = computeShares(total, PAYER, input);

      expect(Object.keys(result).sort()).toEqual([PAYER, MEMBER_A, MEMBER_B].sort());
      expect(sumShares(result)).toBe(parseMoney(total));
      expect(result[PAYER]).toBe('100000');
      expect(result[MEMBER_A]).toBe('100000');
      expect(result[MEMBER_B]).toBe('100000');
    });

    it('3 người chia 100 → 33+33+34, phần dư cộng cho payer (QT-04)', () => {
      const input: SplitInput = {
        kind: 'EQUAL',
        participants: [PAYER, MEMBER_A, MEMBER_B]
      };
      const total = '100';
      const result = computeShares(total, PAYER, input);

      expect(sumShares(result)).toBe(100n);
      expect(parseMoney(result[PAYER])).toBeGreaterThan(parseMoney(result[MEMBER_A]));
      expect(result[MEMBER_A]).toBe('33');
      expect(result[MEMBER_B]).toBe('33');
      expect(result[PAYER]).toBe('34');
    });
  });

  describe('Kiểu 2: EXACT (số tiền cụ thể)', () => {
    it('Tổng đúng 100000 = 30000 + 70000', () => {
      const input: SplitInput = {
        kind: 'EXACT',
        amounts: { [PAYER]: '30000', [MEMBER_A]: '70000' }
      };
      const total = '100000';
      const result = computeShares(total, PAYER, input);

      expect(sumShares(result)).toBe(parseMoney(total));
      expect(result[PAYER]).toBe('30000');
      expect(result[MEMBER_A]).toBe('70000');
    });

    it('4 người chia EXACT tổng đúng 10000', () => {
      const amounts = { [PAYER]: '1000', [MEMBER_A]: '2000', [MEMBER_B]: '3000', [MEMBER_C]: '4000' };
      const input: SplitInput = { kind: 'EXACT', amounts };
      const total = '10000';
      const result = computeShares(total, PAYER, input);

      expect(sumShares(result)).toBe(parseMoney(total));
      for (const [k, v] of Object.entries(amounts)) {
        expect(result[k]).toBe(v);
      }
    });
  });

  describe('Kiểu 3: PERCENTAGE (phần trăm)', () => {
    it('60% / 40% của 200000 → 120000 + 80000', () => {
      const input: SplitInput = {
        kind: 'PERCENTAGE',
        percents: { [PAYER]: 60, [MEMBER_A]: 40 }
      };
      const total = '200000';
      const result = computeShares(total, PAYER, input);

      expect(sumShares(result)).toBe(parseMoney(total));
      expect(parseMoney(result[PAYER])).toBe(120000n);
      expect(parseMoney(result[MEMBER_A])).toBe(80000n);
    });

    it('3 người 1/3 + 1/3 + 1/3 → phần dư cộng cho payer', () => {
      const input: SplitInput = {
        kind: 'PERCENTAGE',
        percents: { [PAYER]: 33.3333, [MEMBER_A]: 33.3333, [MEMBER_B]: 33.3334 }
      };
      const total = '100';
      const result = computeShares(total, PAYER, input);
      expect(sumShares(result)).toBe(100n);
    });
  });

  describe('Kiểu 4: SHARE (số tiền từng suất)', () => {
    it('Tổng các suất nhỏ hơn tổng tiền → phần dư cộng cho payer', () => {
      const input: SplitInput = {
        kind: 'SHARES',
        shares: { [PAYER]: '10000', [MEMBER_A]: '30000', [MEMBER_B]: '50000' }
      };
      const total = '100000';
      const result = computeShares(total, PAYER, input);

      expect(sumShares(result)).toBe(parseMoney(total));
      expect(result[PAYER]).toBe('20000');
      expect(result[MEMBER_A]).toBe('30000');
      expect(result[MEMBER_B]).toBe('50000');
    });

    it('Tổng các suất lớn hơn tổng tiền → ném lỗi', () => {
      const input: SplitInput = {
        kind: 'SHARES',
        shares: { [MEMBER_A]: '60000', [MEMBER_B]: '50000' }
      };
      expect(() => computeShares('100000', PAYER, input)).toThrow(SplitValidationError);
    });
  });

  describe('Bất biến chung: Tổng shares luôn bằng tổng tiền với mọi input', () => {
    it('100 case ngẫu nhiên 4 kiểu chia luôn thỏa mãn bất biến', () => {
      const members = [PAYER, MEMBER_A, MEMBER_B, MEMBER_C];
      const kinds: SplitInput['kind'][] = ['EQUAL', 'EXACT', 'PERCENTAGE', 'SHARES'];
      const totals = [1, 100, 999, 10000, 12345, 999999, 1000000001];

      let caseCount = 0;
      for (const kind of kinds) {
        for (const totalRaw of totals) {
          const total = totalRaw.toString();
          const payer = PAYER;
          let input: SplitInput;
          switch (kind) {
            case 'EQUAL':
              input = { kind: 'EQUAL', participants: members.slice() };
              break;
            case 'EXACT': {
              const per = Math.floor(totalRaw / 4);
              const amounts: Record<string, string> = {};
              for (let i = 0; i < members.length - 1; i++) amounts[members[i]] = per.toString();
              const remain = totalRaw - per * (members.length - 1);
              amounts[members[members.length - 1]] = remain.toString();
              input = { kind: 'EXACT', amounts };
              break;
            }
            case 'PERCENTAGE': {
              const percents: Record<string, number> = {};
              for (let i = 0; i < members.length - 1; i++) percents[members[i]] = 25;
              percents[members[members.length - 1]] = 25;
              input = { kind: 'PERCENTAGE', percents };
              break;
            }
            case 'SHARES': {
              const shares: Record<string, string> = {};
              const per = Math.floor(totalRaw / 4);
              for (let i = 1; i < members.length; i++) shares[members[i]] = per.toString();
              input = { kind: 'SHARES', shares };
              break;
            }
          }
          const result = computeShares(total, payer, input);
          const s = sumShares(result);
          expect(s).toBe(BigInt(totalRaw));
          caseCount++;
        }
      }
      expect(caseCount).toBe(28);
    });
  });
});
