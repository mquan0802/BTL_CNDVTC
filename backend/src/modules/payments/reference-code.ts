import { randomInt } from 'node:crypto';

/**
 * Mã tham chiếu `BTL` + 6 ký tự Crockford Base32 (spec cổng lắng nghe thông báo
 * ngân hàng, Phụ lục C). Bỏ `I O U L` để không nhầm với `1 0 5`, và vì lý do
 * đó cũng để sẵn trong trường nội dung chuyển khoản của VietQR — ngân hàng có
 * thể viết hoa/thường khác nhau nhưng không đổi chữ số.
 *
 * 32 ký tự đúng Crockford Base32: 10 chữ số + 22 chữ cái (A-Z trừ I, L, O, U).
 */
export const CROCKFORD_BASE32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/** Khớp đúng bảng chữ trên — dùng ở phía nhận (parser) để tìm lại mã trong văn bản thô. */
export const REFERENCE_CODE_PATTERN = /\bBTL[0-9A-HJKMNP-TV-Z]{6}\b/;

export function generateReferenceCode(): string {
  let suffix = '';
  for (let i = 0; i < 6; i++) {
    suffix += CROCKFORD_BASE32[randomInt(CROCKFORD_BASE32.length)];
  }
  return `BTL${suffix}`;
}
