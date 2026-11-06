import { randomInt } from 'node:crypto';

/**
 * Mã tham chiếu = tiền tố + 6 ký tự Crockford Base32 (spec cổng lắng nghe thông báo ngân hàng,
 * Phụ lục C). Đuôi bỏ `I O U L` để không nhầm với `1 0 5` khi người gõ tay — vì lý do đó cũng để
 * sẵn trong trường nội dung chuyển khoản của VietQR: ngân hàng có thể đổi hoa/thường nhưng không đổi chữ số.
 *
 * 32 ký tự đúng Crockford Base32: 10 chữ số + 22 chữ cái (A-Z trừ I, L, O, U).
 */
export const CROCKFORD_BASE32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

const SUFFIX = '[0-9A-HJKMNP-TV-Z]{6}';
const DEFAULT_PREFIX = 'BTL';

/** Tiền tố là chữ cố định, không do người gõ — chỉ cần in hoa và ngắn để vừa trường nội dung VietQR. */
export function isValidReferenceCodePrefix(prefix: string): boolean {
  return /^[A-Z]{2,5}$/.test(prefix);
}

// ponytail: trạng thái cấp module, nạp đúng một lần lúc khởi động (RefCodePrefixesLoader) từ env +
// bảng ref_code_prefixes. Giữ cho findReferenceCode là hàm thuần đồng bộ, không phải đọc DB mỗi
// thông báo. Tiền tố chỉ đổi khi đổi env, mà đổi env thì server khởi động lại.
let currentPrefix = DEFAULT_PREFIX;
let knownPrefixes = [DEFAULT_PREFIX];
let pattern = buildPattern(knownPrefixes);

/** `current` sinh mã mới; mọi tiền tố trong `known` (luôn gồm cả `current`) đều được nhận diện. */
export function configureReferenceCodes(current: string, known: readonly string[]): void {
  currentPrefix = current;
  knownPrefixes = [...new Set([current, ...known])];
  pattern = buildPattern(knownPrefixes);
}

/** Danh sách gửi xuống máy để bộ lọc Kotlin dựng đúng mẫu này (Mục 3.2). */
export function referenceCodePrefixes(): string[] {
  return [...knownPrefixes];
}

/** Dùng ở phía nhận (parser, kiểm quy tắc) để tìm lại mã trong văn bản thô. */
export function referenceCodePattern(): RegExp {
  return pattern;
}

export function generateReferenceCode(): string {
  let suffix = '';
  for (let i = 0; i < 6; i++) {
    suffix += CROCKFORD_BASE32[randomInt(CROCKFORD_BASE32.length)];
  }
  return `${currentPrefix}${suffix}`;
}

function buildPattern(prefixes: readonly string[]): RegExp {
  // Dài trước để AB/ABC không nuốt nhầm nhau; đuôi cố định 6 ký tự + \b mới là thứ tách hẳn.
  const alternatives = [...prefixes].sort((a, b) => b.length - a.length).join('|');
  return new RegExp(`\\b(?:${alternatives})${SUFFIX}\\b`);
}
