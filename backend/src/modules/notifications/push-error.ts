/**
 * Phân loại lỗi gửi push (spec cổng thông báo, Mục 5). Toàn hàm thuần — không chạm DB, không chạm mạng.
 * Chuỗi mã đối chiếu với firebase-admin@14 đã cài (lib/messaging/error.js, lib/app/error.js) và bảng
 * https://firebase.google.com/docs/cloud-messaging/error-codes — bản nháp đầu của spec ghi
 * `sender-id-mismatch` và `quota-exceeded`, cả hai đều KHÔNG tồn tại.
 */
export type PushErrorKind = 'DEAD_TOKEN' | 'PERMANENT' | 'TRANSIENT';

export const MAX_ATTEMPTS = 5;

/**
 * Giây chờ SAU lần thử thứ n (phần tử n-1). Phần tử cuối không bao giờ dùng để thử lại — hết lượt là
 * FAILED — nhưng vẫn phải có giá trị để câu SQL nhận việc không ra NULL.
 */
export const BACKOFF_SECONDS = [30, 120, 600, 1800, 1800] as const;

/** Token không bao giờ dùng lại được → xoá khỏi `device_tokens`. */
const DEAD_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token'
]);

/** Lần sau có cơ hội khác đi. */
const TRANSIENT_CODES = new Set([
  'messaging/server-unavailable',
  'messaging/internal-error',
  'messaging/message-rate-exceeded',
  'messaging/device-message-rate-exceeded',
  'app/network-error',
  'app/network-timeout'
]);

export function classifyPushError(code: string | undefined): PushErrorKind {
  // Lỗi mạng thô (ECONNRESET, timeout, DNS) không mang mã FCM — đúng là loại nên thử lại.
  if (code === undefined) return 'TRANSIENT';
  if (DEAD_TOKEN_CODES.has(code)) return 'DEAD_TOKEN';
  if (TRANSIENT_CODES.has(code)) return 'TRANSIENT';
  // Có mã mà không nằm trong bảng (kể cả mismatched-credential, authentication-error…) là lỗi của mình
  // hoặc của cấu hình. Hỏng ồn ào hơn hỏng im lặng: cho nó hiện ra ngay lần đầu thay vì thử lại 5 lần.
  return 'PERMANENT';
}

export interface TokenResult {
  token: string;
  ok: boolean;
  code?: string;
}

export interface DeliveryVerdict {
  outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT';
  error: string | null;
  deadTokens: string[];
}

/** Gộp kết quả từng token của một người thành một phán quyết cho dòng delivery (spec Mục 5.4). */
export function aggregateTokenResults(results: TokenResult[]): DeliveryVerdict {
  if (results.length === 0) return { outcome: 'PERMANENT', error: 'NO_TOKEN', deadTokens: [] };

  const failed = results.filter((r) => !r.ok);
  const deadTokens = failed.filter((r) => classifyPushError(r.code) === 'DEAD_TOKEN').map((r) => r.token);

  if (failed.length < results.length) return { outcome: 'SENT', error: null, deadTokens };

  const transient = failed.find((r) => classifyPushError(r.code) === 'TRANSIENT');
  if (transient) return { outcome: 'TRANSIENT', error: transient.code ?? 'NETWORK', deadTokens };

  return { outcome: 'PERMANENT', error: failed[0].code ?? 'UNKNOWN', deadTokens };
}
