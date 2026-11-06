import { evaluateTransition, maxPayableAmount, rolesOf, SettlementRole } from './settlement-rules';

const roles = (...r: SettlementRole[]) => new Set<SettlementRole>(r);

describe('evaluateTransition', () => {
  it('MARK_PAID: PENDING -> AWAITING_CONFIRMATION chỉ cho người trả', () => {
    expect(evaluateTransition('MARK_PAID', 'PENDING', roles('PAYER'))).toEqual({
      ok: true,
      to: 'AWAITING_CONFIRMATION'
    });
    expect(evaluateTransition('MARK_PAID', 'PENDING', roles('PAYEE'))).toEqual({ ok: false, reason: 'FORBIDDEN' });
    expect(evaluateTransition('MARK_PAID', 'AWAITING_CONFIRMATION', roles('PAYER'))).toEqual({
      ok: false,
      reason: 'INVALID_TRANSITION'
    });
  });

  it('MARK_PAID do hệ thống (trục A — thông báo tiền ra): chỉ từ PENDING', () => {
    expect(evaluateTransition('MARK_PAID', 'PENDING', roles('SYSTEM'))).toEqual({
      ok: true,
      to: 'AWAITING_CONFIRMATION'
    });
    expect(evaluateTransition('MARK_PAID', 'COMPLETED', roles('SYSTEM'))).toEqual({
      ok: false,
      reason: 'INVALID_TRANSITION'
    });
  });

  it('DECLINE: người trả từ chối PENDING, người nhận từ chối AWAITING_CONFIRMATION', () => {
    expect(evaluateTransition('DECLINE', 'PENDING', roles('PAYER'))).toEqual({ ok: true, to: 'REJECTED' });
    expect(evaluateTransition('DECLINE', 'PENDING', roles('PAYEE'))).toEqual({ ok: false, reason: 'FORBIDDEN' });
    expect(evaluateTransition('DECLINE', 'AWAITING_CONFIRMATION', roles('PAYEE'))).toEqual({
      ok: true,
      to: 'REJECTED'
    });
    expect(evaluateTransition('DECLINE', 'AWAITING_CONFIRMATION', roles('PAYER'))).toEqual({
      ok: false,
      reason: 'FORBIDDEN'
    });
  });

  it('CANCEL: chỉ người tạo, từ PENDING hoặc AWAITING_CONFIRMATION', () => {
    expect(evaluateTransition('CANCEL', 'PENDING', roles('CREATOR'))).toEqual({ ok: true, to: 'CANCELLED' });
    expect(evaluateTransition('CANCEL', 'AWAITING_CONFIRMATION', roles('CREATOR'))).toEqual({
      ok: true,
      to: 'CANCELLED'
    });
    expect(evaluateTransition('CANCEL', 'PENDING', roles('PAYER'))).toEqual({ ok: false, reason: 'FORBIDDEN' });
    expect(evaluateTransition('CANCEL', 'COMPLETED', roles('CREATOR'))).toEqual({
      ok: false,
      reason: 'INVALID_TRANSITION'
    });
  });

  it('CONFIRM: chỉ người nhận, chỉ từ AWAITING_CONFIRMATION', () => {
    expect(evaluateTransition('CONFIRM', 'AWAITING_CONFIRMATION', roles('PAYEE'))).toEqual({
      ok: true,
      to: 'COMPLETED'
    });
    expect(evaluateTransition('CONFIRM', 'AWAITING_CONFIRMATION', roles('PAYER'))).toEqual({
      ok: false,
      reason: 'FORBIDDEN'
    });
    expect(evaluateTransition('CONFIRM', 'AWAITING_CONFIRMATION', roles())).toEqual({
      ok: false,
      reason: 'FORBIDDEN'
    });
    expect(evaluateTransition('CONFIRM', 'PENDING', roles('PAYEE'))).toEqual({
      ok: false,
      reason: 'INVALID_TRANSITION'
    });
  });

  it('COMPLETE (hệ thống): từ PENDING hoặc AWAITING_CONFIRMATION, không từ trạng thái cuối', () => {
    expect(evaluateTransition('COMPLETE', 'PENDING', roles('SYSTEM'))).toEqual({ ok: true, to: 'COMPLETED' });
    expect(evaluateTransition('COMPLETE', 'AWAITING_CONFIRMATION', roles('SYSTEM'))).toEqual({
      ok: true,
      to: 'COMPLETED'
    });
    for (const terminal of ['COMPLETED', 'REJECTED', 'CANCELLED'] as const) {
      expect(evaluateTransition('COMPLETE', terminal, roles('SYSTEM'))).toEqual({
        ok: false,
        reason: 'INVALID_TRANSITION'
      });
    }
  });
});

describe('rolesOf', () => {
  const s = { payerMemberId: 'p', payeeMemberId: 'q', createdByMemberId: 'q' };

  it('xác định đúng vai trò của từng thành viên', () => {
    expect(rolesOf(s, 'p')).toEqual(new Set(['PAYER']));
    expect(rolesOf(s, 'q')).toEqual(new Set(['PAYEE', 'CREATOR']));
    expect(rolesOf(s, 'x')).toEqual(new Set());
  });
});

describe('maxPayableAmount (QT-17, ba ca của Mục 7.5)', () => {
  it('A 0, B 0 → 0', () => {
    expect(maxPayableAmount(0n, 0n)).toBe(0n);
  });
  it('A +100.000, B −50.000 → 50.000', () => {
    expect(maxPayableAmount(-50_000n, 100_000n)).toBe(50_000n);
  });
  it('A +30.000, B −50.000 → 30.000', () => {
    expect(maxPayableAmount(-50_000n, 30_000n)).toBe(30_000n);
  });
  it('người trả đang dương hoặc người nhận đang âm → 0', () => {
    expect(maxPayableAmount(20_000n, 100_000n)).toBe(0n);
    expect(maxPayableAmount(-50_000n, -10_000n)).toBe(0n);
  });
});
