import { consentAccessError, consentEventHash, consentHash, scopeCovers } from './credit-sharing.logic';

const NOW = new Date('2026-12-13T10:00:00.000Z');
const LATER = new Date('2026-12-20T10:00:00.000Z');

describe('eKYC EK-03: hàm thuần chia sẻ hồ sơ', () => {
  it('phạm vi rộng phủ phạm vi hẹp, không ngược lại', () => {
    expect(scopeCovers('SCORE_AND_HISTORY_12M', 'SCORE')).toBe(true);
    expect(scopeCovers('SCORE', 'SCORE')).toBe(true);
    expect(scopeCovers('SCORE', 'SCORE_AND_HISTORY_12M')).toBe(false);
  });

  const approved = { status: 'APPROVED', revokedAt: null, expiresAt: LATER, scope: 'SCORE' as const };

  it('consentAccessError: chưa ký → đã rút → hết hạn → vượt phạm vi', () => {
    expect(consentAccessError({ ...approved, status: 'PENDING' }, 'SCORE', NOW)).toBe('CONSENT_NOT_APPROVED');
    expect(consentAccessError({ ...approved, status: 'DECLINED' }, 'SCORE', NOW)).toBe('CONSENT_NOT_APPROVED');
    expect(consentAccessError({ ...approved, revokedAt: NOW }, 'SCORE', NOW)).toBe('CONSENT_REVOKED');
    expect(consentAccessError({ ...approved, expiresAt: NOW }, 'SCORE', NOW)).toBe('CONSENT_EXPIRED');
    expect(consentAccessError(approved, 'SCORE_AND_HISTORY_12M', NOW)).toBe('SCOPE_NOT_GRANTED');
    expect(consentAccessError(approved, 'SCORE', NOW)).toBeNull();
  });

  it('consentHash đổi khi đổi bất kỳ trường nào của bằng chứng', () => {
    const base = {
      userId: 'u',
      lenderId: 'l',
      scope: 'SCORE',
      purpose: 'Vay',
      expiresAt: LATER,
      consentTextVersion: '2026-12',
      stepUpVerificationId: 'v',
      decidedAt: NOW
    };
    const hash = consentHash(base);
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
    expect(consentHash({ ...base })).toBe(hash);
    for (const change of [
      { scope: 'SCORE_AND_HISTORY_12M' },
      { purpose: 'Vay mua nhà' },
      { expiresAt: NOW },
      { stepUpVerificationId: 'v2' },
      { consentTextVersion: '2027-01' }
    ]) {
      expect(consentHash({ ...base, ...change })).not.toBe(hash);
    }
  });

  it('consentEventHash phân biệt loại sự kiện', () => {
    const e = { consentId: 'c', userId: 'u', lenderId: 'l', type: 'APPROVED', createdAt: NOW };
    expect(consentEventHash(e)).not.toBe(consentEventHash({ ...e, type: 'REVOKED' }));
  });
});
