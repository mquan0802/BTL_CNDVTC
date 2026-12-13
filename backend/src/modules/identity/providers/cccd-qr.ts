import { ageOn } from '../identity.logic';
import { IdentityDocument } from './ekyc-provider.interface';

/** Tuổi phải đổi thẻ (Luật Căn cước 2023, Điều 21); cấp trong 2 năm trước mốc thì dùng tới mốc sau. */
const RENEWAL_AGES = [14, 25, 40, 60];

/** `ddmmyyyy` → `YYYY-MM-DD`, `null` nếu không phải ngày có thật. */
function isoDate(ddmmyyyy: string | undefined): string | null {
  const m = /^(\d{2})(\d{2})(\d{4})$/.exec(ddmmyyyy ?? '');
  if (!m) return null;
  const iso = `${m[3]}-${m[2]}-${m[1]}`;
  const date = new Date(`${iso}T00:00:00Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().startsWith(iso) ? iso : null;
}

/** Hạn thẻ suy từ ngày sinh và ngày cấp; `null` = cấp từ 58 tuổi, không thời hạn. */
export function cccdExpiry(dateOfBirth: string, issueDate: string): string | null {
  const ageAtIssue = ageOn(dateOfBirth, issueDate);
  const age = RENEWAL_AGES.find((a) => ageAtIssue < a - 2);
  return age === undefined ? null : `${Number(dateOfBirth.slice(0, 4)) + age}${dateOfBirth.slice(4)}`;
}

/**
 * Đọc nội dung mã QR in trên CCCD gắn chip / thẻ căn cước:
 * `số CCCD|số CMND cũ|họ tên|ngày sinh ddmmyyyy|giới tính|nơi thường trú|ngày cấp ddmmyyyy`.
 */
export function parseCccdQr(text: string): IdentityDocument | null {
  const [idNumber, , fullName, dob, , , issued] = text.split('|');
  const dateOfBirth = isoDate(dob);
  const issueDate = isoDate(issued);
  if (!/^\d{12}$/.test(idNumber) || !fullName?.trim() || !dateOfBirth || !issueDate) return null;
  return { idNumber, fullName: fullName.trim(), dateOfBirth, expiryDate: cccdExpiry(dateOfBirth, issueDate) };
}
