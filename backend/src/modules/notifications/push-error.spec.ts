import { aggregateTokenResults, BACKOFF_SECONDS, classifyPushError, MAX_ATTEMPTS, TokenResult } from './push-error';

describe('classifyPushError', () => {
  // Chuỗi mã đối chiếu với node_modules/firebase-admin@14 (lib/messaging/error.js, lib/app/error.js)
  // và https://firebase.google.com/docs/cloud-messaging/error-codes
  it.each([
    ['messaging/registration-token-not-registered', 'DEAD_TOKEN'],
    ['messaging/invalid-registration-token', 'DEAD_TOKEN'],
    ['messaging/server-unavailable', 'TRANSIENT'],
    ['messaging/internal-error', 'TRANSIENT'],
    ['messaging/message-rate-exceeded', 'TRANSIENT'],
    ['messaging/device-message-rate-exceeded', 'TRANSIENT'],
    ['app/network-error', 'TRANSIENT'],
    ['app/network-timeout', 'TRANSIENT'],
    ['messaging/invalid-argument', 'PERMANENT'],
    ['messaging/invalid-payload', 'PERMANENT'],
    ['messaging/payload-size-limit-exceeded', 'PERMANENT'],
    ['messaging/authentication-error', 'PERMANENT'],
    // firebase-admin@14 phát mã này cho credential APNs sai (tài liệu web ghi `invalid-apns-credentials`).
    ['messaging/third-party-auth-error', 'PERMANENT'],
    // credential của ta sai — KHÔNG phải token chết. Xoá token vì mã này là xoá sạch bảng device_tokens.
    ['messaging/mismatched-credential', 'PERMANENT'],
    // mã chưa từng thấy → PERMANENT cho nó hiện ra trong log, thay vì âm thầm thử lại 5 lần
    ['messaging/mot-ma-chua-tung-thay', 'PERMANENT']
  ])('%s → %s', (code, expected) => {
    expect(classifyPushError(code)).toBe(expected);
  });

  it('không có mã (lỗi mạng thô: ECONNRESET, timeout, DNS) → TRANSIENT', () => {
    expect(classifyPushError(undefined)).toBe('TRANSIENT');
  });
});

describe('backoff', () => {
  it('có đúng MAX_ATTEMPTS mốc, tăng dần, mốc đầu là 30 giây', () => {
    expect(BACKOFF_SECONDS).toHaveLength(MAX_ATTEMPTS);
    expect([...BACKOFF_SECONDS]).toEqual([...BACKOFF_SECONDS].sort((a, b) => a - b));
    expect(BACKOFF_SECONDS[0]).toBe(30);
  });
});

describe('aggregateTokenResults — một người nhiều máy (spec Mục 5.4)', () => {
  const ok = (token: string): TokenResult => ({ token, ok: true });
  const fail = (token: string, code?: string): TokenResult => ({ token, ok: false, code });
  const DEAD = 'messaging/registration-token-not-registered';

  it('không có token nào → PERMANENT NO_TOKEN (chưa cài app thì chờ cũng không có gì tới)', () => {
    expect(aggregateTokenResults([])).toEqual({ outcome: 'PERMANENT', error: 'NO_TOKEN', deadTokens: [] });
  });

  it('một máy nhận được là đủ → SENT, và vẫn báo token chết đi kèm để dọn', () => {
    expect(aggregateTokenResults([ok('a'), fail('b', DEAD)])).toEqual({
      outcome: 'SENT',
      error: null,
      deadTokens: ['b']
    });
  });

  it('tất cả hỏng, có ít nhất một lỗi thoáng qua → TRANSIENT', () => {
    expect(aggregateTokenResults([fail('a', DEAD), fail('b', 'messaging/server-unavailable')])).toEqual({
      outcome: 'TRANSIENT',
      error: 'messaging/server-unavailable',
      deadTokens: ['a']
    });
  });

  it('lỗi mạng thô không mang mã → TRANSIENT với error = NETWORK', () => {
    expect(aggregateTokenResults([fail('a')])).toMatchObject({ outcome: 'TRANSIENT', error: 'NETWORK' });
  });

  it('tất cả hỏng vĩnh viễn → PERMANENT kèm mã đầu tiên', () => {
    expect(
      aggregateTokenResults([fail('a', 'messaging/invalid-payload'), fail('b', 'messaging/invalid-argument')])
    ).toEqual({
      outcome: 'PERMANENT',
      error: 'messaging/invalid-payload',
      deadTokens: []
    });
  });

  it('tất cả token đều chết → PERMANENT và liệt kê hết token chết để xoá', () => {
    expect(aggregateTokenResults([fail('a', DEAD), fail('b', DEAD)])).toEqual({
      outcome: 'PERMANENT',
      error: DEAD,
      deadTokens: ['a', 'b']
    });
  });
});
