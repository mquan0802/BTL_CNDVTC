import { createHash } from 'node:crypto';

/**
 * Hàm thuần của eKYC EK-03 (thiết kế mục 5): phạm vi chia sẻ, hash đồng ý, kiểm tra quyền đọc hồ sơ.
 */

export const CREDIT_SHARE_SCOPES = ['SCORE', 'SCORE_AND_HISTORY_12M'] as const;
export type CreditShareScope = (typeof CREDIT_SHARE_SCOPES)[number];

export const MAX_CONSENT_DAYS = 30;
/** Phiên bản văn bản đồng ý hiện ở màn yêu cầu xem hồ sơ. Đổi văn bản thì tăng phiên bản. */
export const CONSENT_TEXT_VERSION = '2026-12';
export const DEMO_LENDER_CODE = 'DEMO_FINANCE';

const SCOPE_RANK: Record<CreditShareScope, number> = { SCORE: 1, SCORE_AND_HISTORY_12M: 2 };

export function scopeCovers(granted: CreditShareScope, requested: CreditShareScope): boolean {
  return SCOPE_RANK[granted] >= SCOPE_RANK[requested];
}

export function sha256Hex(value: string): string {
  return createHash('sha256').update(value).digest('hex');
}

/** Bằng chứng đồng ý (thiết kế 5.4): đủ để chứng minh ai đồng ý cho ai xem gì, đến khi nào, bằng lần quét mặt nào. */
export function consentHash(c: {
  userId: string;
  lenderId: string;
  scope: string;
  purpose: string;
  expiresAt: Date;
  consentTextVersion: string;
  stepUpVerificationId: string;
  decidedAt: Date;
}): string {
  return sha256Hex(
    [
      c.userId,
      c.lenderId,
      c.scope,
      c.purpose,
      c.expiresAt.toISOString(),
      c.consentTextVersion,
      c.stepUpVerificationId,
      c.decidedAt.toISOString()
    ].join('|')
  );
}

export function consentEventHash(e: {
  consentId: string;
  userId: string;
  lenderId: string;
  type: string;
  createdAt: Date;
}): string {
  return sha256Hex([e.consentId, e.userId, e.lenderId, e.type, e.createdAt.toISOString()].join('|'));
}

export type ConsentAccessError = 'CONSENT_NOT_APPROVED' | 'CONSENT_REVOKED' | 'CONSENT_EXPIRED' | 'SCOPE_NOT_GRANTED';

/** Đối tác chỉ đọc được khi đồng ý đã được ký, chưa rút, chưa hết hạn và phủ phạm vi đang xin. */
export function consentAccessError(
  c: { status: string; revokedAt: Date | null; expiresAt: Date | null; scope: CreditShareScope },
  requested: CreditShareScope,
  now: Date
): ConsentAccessError | null {
  if (c.status !== 'APPROVED') return 'CONSENT_NOT_APPROVED';
  if (c.revokedAt !== null) return 'CONSENT_REVOKED';
  if (c.expiresAt === null || c.expiresAt <= now) return 'CONSENT_EXPIRED';
  if (!scopeCovers(c.scope, requested)) return 'SCOPE_NOT_GRANTED';
  return null;
}
