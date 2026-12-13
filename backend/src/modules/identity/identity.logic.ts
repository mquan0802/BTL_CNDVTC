import { createCipheriv, createDecipheriv, createHash, createHmac, randomBytes } from 'node:crypto';
import { VerifyIdentityResult } from './providers/ekyc-provider.interface';

/**
 * Hàm thuần của eKYC EK-01/EK-02 (thiết kế mục 2–4): khoá, mã hoá, quy tắc xét duyệt, hash sự kiện.
 * Không phụ thuộc Nest, không chạm DB.
 */

export const MAX_ATTEMPTS_PER_DAY = 5;
export const MIN_AGE = 18;
/** Hạn của step-up token: đủ để quét mặt xong rồi bấm Lưu. */
export const STEP_UP_TTL_SECONDS = 5 * 60;
/** Khai báo tài khoản nhận tiền lần đầu trong khoảng này sau eKYC thì không phải quét lại (thiết kế 4.2 quy tắc 4). */
export const FRESH_KYC_WINDOW_MS = 15 * 60 * 1000;

/** `PAYOUT_CHANGE`: đổi tài khoản nhận tiền (EK-02). `CONSENT_SIGN`: ký đồng ý chia sẻ hồ sơ (EK-03). */
export type StepUpPurpose = 'PAYOUT_CHANGE' | 'CONSENT_SIGN';

export type IdentityRejectReason =
  | 'DOCUMENT_INVALID'
  | 'DOCUMENT_EXPIRED'
  | 'LIVENESS_FAILED'
  | 'FACE_MISMATCH'
  | 'UNDERAGE'
  | 'IDENTITY_ALREADY_LINKED';

/** Mỗi mục đích một khoá con, để lộ một khoá không kéo theo khoá kia. */
function subKey(masterKey: string, purpose: 'cccd-number' | 'face-reference' | 'step-up-token'): Buffer {
  return createHmac('sha256', masterKey).update(purpose).digest();
}

/** Đủ để phát hiện một CCCD gắn hai tài khoản mà không lưu số CCCD. */
export function hmacIdNumber(masterKey: string, idNumber: string): string {
  return createHmac('sha256', subKey(masterKey, 'cccd-number')).update(idNumber.trim()).digest('hex');
}

/** Khoá ký step-up token — tách khỏi khoá JWT đăng nhập để token đăng nhập không dùng thay được. */
export function stepUpTokenSecret(masterKey: string): string {
  return subKey(masterKey, 'step-up-token').toString('hex');
}

/**
 * Trạng thái mà step-up token được cấp để thay đổi. Token chỉ dùng được khi trạng thái hiện tại còn khớp,
 * nên đổi xong một lần là token hết tác dụng — không cần bảng đánh dấu token đã dùng.
 */
export function payoutSubject(bankCode: string | null, accountNumber: string | null): string {
  return createHash('sha256')
    .update(`${bankCode ?? ''}|${accountNumber ?? ''}`)
    .digest('hex');
}

/** Tên chủ tài khoản kiểu ngân hàng: bỏ dấu, viết hoa, gộp khoảng trắng (`Nguyễn Văn  An` → `NGUYEN VAN AN`). */
export function toBankAccountName(name: string): string {
  return name
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[đĐ]/g, 'D')
    .toUpperCase()
    .replace(/\s+/g, ' ')
    .trim();
}

/** AES-256-GCM. Kết quả: iv (12 byte) ‖ tag (16 byte) ‖ bản mã. */
export function encryptFaceReference(masterKey: string, image: Buffer): Buffer {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', subKey(masterKey, 'face-reference'), iv);
  const encrypted = Buffer.concat([cipher.update(image), cipher.final()]);
  return Buffer.concat([iv, cipher.getAuthTag(), encrypted]);
}

/** Dùng ở EK-02/EK-03 (so khớp lại khuôn mặt). Sai khoá hoặc dữ liệu bị sửa thì ném lỗi. */
export function decryptFaceReference(masterKey: string, blob: Buffer): Buffer {
  const decipher = createDecipheriv('aes-256-gcm', subKey(masterKey, 'face-reference'), blob.subarray(0, 12));
  decipher.setAuthTag(blob.subarray(12, 28));
  return Buffer.concat([decipher.update(blob.subarray(28)), decipher.final()]);
}

/** Ngày hôm nay theo giờ Việt Nam, YYYY-MM-DD. */
export function vietnamToday(now: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }).format(now);
}

/** Tuổi tròn tại ngày `today` (YYYY-MM-DD); ngày dạng ISO nên so chuỗi được. */
export function ageOn(dateOfBirth: string, today: string): number {
  const years = Number(today.slice(0, 4)) - Number(dateOfBirth.slice(0, 4));
  return today.slice(5) >= dateOfBirth.slice(5) ? years : years - 1;
}

/** Quy tắc 1–4 ở bảng 3.4. Quy tắc 5 (trùng CCCD) cần DB nên service tự kiểm. */
export function evaluateVerification(
  result: VerifyIdentityResult,
  today: string,
  faceMatchThreshold: number
): IdentityRejectReason | null {
  if (!result.document) return 'DOCUMENT_INVALID';
  const faceReason = evaluateFaceCheck(result, faceMatchThreshold);
  if (faceReason) return faceReason;
  if (result.document.expiryDate !== null && result.document.expiryDate < today) return 'DOCUMENT_EXPIRED';
  if (ageOn(result.document.dateOfBirth, today) < MIN_AGE) return 'UNDERAGE';
  return null;
}

/** Người thật và đúng mặt — dùng cho cả xác minh lần đầu lẫn step-up. */
export function evaluateFaceCheck(
  result: { isLive: boolean; faceMatchScore: number },
  faceMatchThreshold: number
): 'LIVENESS_FAILED' | 'FACE_MISMATCH' | null {
  if (!result.isLive) return 'LIVENESS_FAILED';
  if (result.faceMatchScore < faceMatchThreshold) return 'FACE_MISMATCH';
  return null;
}

/** Hash neo lên blockchain (thiết kế mục 3.6): không chứa dữ liệu cá nhân dạng rõ. */
export function identityEventHash(event: {
  userId: string;
  kind: string;
  result: string;
  idNumberHmac: string | null;
  providerRef: string | null;
  purpose?: string | null;
  createdAt: Date;
}): string {
  const fields = [
    event.userId,
    event.kind,
    event.result,
    event.idNumberHmac ?? '',
    event.providerRef ?? '',
    event.createdAt.toISOString()
  ];
  // Chỉ nối `purpose` khi có, để hash của các dòng ghi trước khi có cột này không đổi.
  if (event.purpose) fields.push(event.purpose);
  return createHash('sha256').update(fields.join('|')).digest('hex');
}
