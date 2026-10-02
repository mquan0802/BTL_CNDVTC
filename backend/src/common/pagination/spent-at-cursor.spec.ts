import { BusinessException } from 'src/common/exceptions/business.exception';
import { decodeSpentAtCursor, encodeSpentAtCursor } from './spent-at-cursor';

describe('spent-at cursor codec', () => {
  it('round-trips spentAt and id through encode/decode', () => {
    const spentAt = new Date('2026-09-28T12:00:00.000Z');
    const encoded = encodeSpentAtCursor(spentAt, 'expense-1');

    const decoded = decodeSpentAtCursor(encoded);

    expect(decoded.spentAt.toISOString()).toBe(spentAt.toISOString());
    expect(decoded.id).toBe('expense-1');
  });

  it('rejects a cursor that is not valid base64url JSON', () => {
    expect(() => decodeSpentAtCursor('not-a-cursor')).toThrow(BusinessException);
  });

  it('rejects a cursor whose spentAt is not a valid date', () => {
    const bogus = Buffer.from(JSON.stringify({ spentAt: 'not-a-date', id: 'x' }), 'utf8').toString('base64url');
    expect(() => decodeSpentAtCursor(bogus)).toThrow(BusinessException);
  });
});
