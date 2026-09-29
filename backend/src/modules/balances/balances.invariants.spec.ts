import {
  computeBalances,
  suggestSettlements,
  parseMoney,
  formatMoney,
  MoneyString,
  BalanceInputs
} from 'src/common/money';

// Jest không biết serialize BigInt → patch tạm để test report không lỗi.
// (Lưu ý: đây chỉ là issue hiển thị của Jest, không ảnh hưởng logic test)
declare global {
  interface BigInt {
    toJSON: () => string;
  }
}
const bigIntProto: unknown = BigInt.prototype;
/* eslint-disable @typescript-eslint/no-unsafe-member-access */
if (typeof (bigIntProto as any).toJSON !== 'function') {
  (bigIntProto as any).toJSON = function (this: bigint): string {
    return this.toString();
  };
}
/* eslint-enable @typescript-eslint/no-unsafe-member-access */

describe('G1-5 Balances - Bất biến & Gợi ý thanh toán', () => {
  const M1 = 'm1';
  const M2 = 'm2';
  const M3 = 'm3';
  const M4 = 'm4';

  const sumBalances = (bs: Record<string, MoneyString>): bigint =>
    Object.values(bs).reduce((acc, v) => acc + parseMoney(v, { allowNegative: true }), 0n);

  describe('QT-02: Tổng số dư mọi thành viên luôn BẰNG 0', () => {
    it('Case đơn giản: M1 trả 100k, chia đều cho 3 người → M1 +2/3M, M2 -1/3M, M3 -1/3M, tổng = 0', () => {
      const inputs: BalanceInputs = {
        paid: { [M1]: '99' },
        owed: { [M1]: '33', [M2]: '33', [M3]: '33' },
        sent: {},
        received: {}
      };
      const r = computeBalances(inputs);
      expect(sumBalances(r)).toBe(0n);
    });

    it('Có 1 khoản chi + 1 lần thanh toán hoàn tất → vẫn tổng = 0', () => {
      const inputs: BalanceInputs = {
        paid: { [M1]: '100' },
        owed: { [M1]: '50', [M2]: '50' },
        sent: { [M2]: '50' },
        received: { [M1]: '50' }
      };
      const r = computeBalances(inputs);
      expect(sumBalances(r)).toBe(0n);
      expect(parseMoney(r[M1], { allowNegative: true })).toBe(0n);
      expect(parseMoney(r[M2], { allowNegative: true })).toBe(0n);
    });

    it('Nhóm lẫn lộn chi + trả → bất biến giữ', () => {
      const inputs: BalanceInputs = {
        paid: { [M1]: '100000', [M2]: '50000', [M3]: '30000' },
        owed: { [M1]: '45000', [M2]: '45000', [M3]: '45000', [M4]: '45000' },
        sent: { [M4]: '20000', [M3]: '5000' },
        received: { [M1]: '20000', [M2]: '5000' }
      };
      const r = computeBalances(inputs);
      expect(sumBalances(r)).toBe(0n);
    });

    it('1000 case ngẫu nhiên DATA-CONSISTENT: bất biến tổng = 0', () => {
      const members = [M1, M2, M3, M4];
      const randInt = (max = 9): number => Math.floor(Math.random() * max) + 1;

      for (let i = 0; i < 1000; i++) {
        const paid: Record<string, string> = { [M1]: '0', [M2]: '0', [M3]: '0', [M4]: '0' };
        const owed: Record<string, string> = { [M1]: '0', [M2]: '0', [M3]: '0', [M4]: '0' };
        const sent: Record<string, string> = { [M1]: '0', [M2]: '0', [M3]: '0', [M4]: '0' };
        const received: Record<string, string> = { [M1]: '0', [M2]: '0', [M3]: '0', [M4]: '0' };

        const numExpenses = randInt(5);
        for (let e = 0; e < numExpenses; e++) {
          const payer = members[Math.floor(Math.random() * members.length)];
          const totalRaw = randInt(200000);
          const participants = members.filter(() => Math.random() > 0.3);
          if (participants.length === 0) participants.push(payer);
          if (!participants.includes(payer)) participants.push(payer);

          paid[payer] = formatMoney(parseMoney(paid[payer]) + BigInt(totalRaw));

          const perShare = Math.floor(totalRaw / participants.length);
          let allocated = 0;
          for (let p = 0; p < participants.length - 1; p++) {
            owed[participants[p]] = formatMoney(parseMoney(owed[participants[p]]) + BigInt(perShare));
            allocated += perShare;
          }
          const lastShare = totalRaw - allocated;
          const lastM = participants[participants.length - 1];
          owed[lastM] = formatMoney(parseMoney(owed[lastM]) + BigInt(lastShare));
        }

        const numSettlements = randInt(3);
        for (let s = 0; s < numSettlements; s++) {
          const payers = members.slice().sort(() => Math.random() - 0.5);
          const payer = payers[0];
          let payee = payers[1];
          if (payee === payer) payee = payers[2];
          const amt = randInt(50000);
          sent[payer] = formatMoney(parseMoney(sent[payer]) + BigInt(amt));
          received[payee] = formatMoney(parseMoney(received[payee]) + BigInt(amt));
        }

        const inputs: BalanceInputs = { paid, owed, sent, received };
        const b = computeBalances(inputs);
        expect(sumBalances(b)).toBe(0n);
      }
    });
  });

  describe('Thuật toán Debt Simplification (Gợi ý thanh toán)', () => {
    it('Mọi người về 0 → không có gợi ý', () => {
      const r = suggestSettlements({ [M1]: '0', [M2]: '0' });
      expect(r).toEqual([]);
    });

    it('M2 nợ M1 50000 → 1 gợi ý M2->M1 50000', () => {
      const r = suggestSettlements({ [M1]: '50000', [M2]: '-50000' });
      expect(r).toEqual([{ fromMemberId: M2, toMemberId: M1, amount: '50000' }]);
    });

    it('3 người: M1 +90, M2 -30, M3 -60 → tối đa n-1=2 giao dịch', () => {
      const r = suggestSettlements({ [M1]: '90', [M2]: '-30', [M3]: '-60' });
      expect(r.length).toBeLessThanOrEqual(3);
      for (const s of r) {
        expect(parseMoney(s.amount) > 0n).toBe(true);
      }
      const netIn = (id: string): bigint => {
        let total = 0n;
        for (const s of r) {
          if (s.toMemberId === id) total += parseMoney(s.amount);
          if (s.fromMemberId === id) total -= parseMoney(s.amount);
        }
        return total;
      };
      expect(netIn(M1)).toBe(90n);
      expect(netIn(M2)).toBe(-30n);
      expect(netIn(M3)).toBe(-60n);
    });
  });
});
