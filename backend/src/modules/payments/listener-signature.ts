import { createHash, createHmac, timingSafeEqual } from 'node:crypto';

/**
 * Hàm thuần cho danh tính thiết bị lắng nghe (spec cổng lắng nghe, Mục 2.2 và 4.3). Không
 * phụ thuộc Nest, không chạm DB. Kotlin phải làm y hệt từng byte:
 *
 *   deviceSecret = hex( HMAC-SHA256(key = LISTENER_MASTER_KEY, msg = deviceId) )
 *   chữ ký       = hex( HMAC-SHA256(key = byte UTF-8 của chuỗi hex deviceSecret,
 *                                   msg = X-Timestamp + "." + thân thô) )
 *
 * Khoá phía máy là byte UTF-8 của CHUỖI hex, không giải mã hex — đơn giản nhất cho cả hai phía.
 */

/** Lớp 2: lệch tối đa 5 phút theo cả hai chiều. */
export const MAX_CLOCK_SKEW_SECONDS = 5 * 60;

export function deriveDeviceSecret(masterKey: string, deviceId: string): string {
  return createHmac('sha256', masterKey).update(deviceId).digest('hex');
}

export function signBankNotification(deviceSecret: string, timestamp: string, rawBody: Buffer | string): string {
  return createHmac('sha256', deviceSecret).update(`${timestamp}.`).update(rawBody).digest('hex');
}

/** So bằng `timingSafeEqual`. Chữ ký không đúng 64 ký tự hex thì sai ngay, không ném lỗi. */
export function verifyBankNotificationSignature(
  deviceSecret: string,
  timestamp: string,
  rawBody: Buffer,
  signature: string | undefined
): boolean {
  if (!signature || !/^[0-9a-fA-F]{64}$/.test(signature)) return false;
  const expected = Buffer.from(signBankNotification(deviceSecret, timestamp, rawBody), 'hex');
  return timingSafeEqual(expected, Buffer.from(signature, 'hex'));
}

/**
 * Khoá chống trùng (lớp 3) do SERVER tự tính từ thân đã ký — không tin header
 * `X-Idempotency-Key`. Cùng thông báo (gói, nội dung, lúc ngân hàng báo) cho cùng khoá, dù
 * gửi lại sau bao lâu và ký lại bao nhiêu lần.
 */
export function bankEventFingerprint(pkg: string, rawText: string, postedAt: number): string {
  return createHash('sha256').update(`${pkg}|${rawText}|${postedAt}`).digest('hex');
}

/** Lớp 2. `timestamp` là chuỗi epoch giây đúng như header — KHÔNG phải `postedAt` (Mục 4.3). */
export function isTimestampFresh(timestamp: string | undefined, nowMs: number): boolean {
  if (!timestamp || !/^\d{1,12}$/.test(timestamp)) return false;
  return Math.abs(Math.floor(nowMs / 1000) - Number(timestamp)) <= MAX_CLOCK_SKEW_SECONDS;
}
