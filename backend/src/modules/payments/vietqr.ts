import { BusinessException } from 'src/common/exceptions/business.exception';
import { VIETQR_BANKS } from 'src/modules/users/constants/vietqr-banks.constant';
import type { PayoutAccount } from 'src/modules/users/interfaces';
import { PaymentErrorCode } from './constants/payment-error-code.constant';
/**
 * Dựng chuỗi VietQR chuẩn EMVCo (Merchant Presented QR), quét được bằng app
 * ngân hàng thật — spec Mục 4.7: "bắt buộc quét thật được, vì tiền là tiền
 * thật". Cấu trúc TLV (Tag-Length-Value) theo chuẩn VietQR của Napas:
 *
 *   00 Payload Format Indicator = "01"
 *   01 Point of Initiation      = "12" (động — có sẵn số tiền)
 *   38 Thông tin người nhận (lồng 00 GUID Napas, 01 lồng tiếp 00 BIN / 01 số TK, 02 dịch vụ)
 *   53 Mã tiền tệ = "704" (VND)
 *   54 Số tiền
 *   58 Mã quốc gia = "VN"
 *   59 Tên người nhận
 *   60 Thành phố
 *   62 Dữ liệu bổ sung (lồng 08 = nội dung chuyển khoản — nơi đặt mã tham chiếu)
 *   63 CRC-16/CCITT-FALSE trên toàn bộ phần trước, tính cả "6304"
 */

const NAPAS_GUID = 'A000000727';
const SERVICE_CODE_ACCOUNT_TRANSFER = 'QRIBFTTA';

function tlv(id: string, value: string): string {
  const length = value.length.toString().padStart(2, '0');
  return `${id}${length}${value}`;
}

/** CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF) — đúng biến thể EMVCo yêu cầu ở tag 63. */
export function crc16CcittFalse(input: string): string {
  let crc = 0xffff;
  for (let i = 0; i < input.length; i++) {
    crc ^= input.charCodeAt(i) << 8;
    for (let bit = 0; bit < 8; bit++) {
      crc = (crc & 0x8000) !== 0 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, '0');
}

export interface BuildVietQrParams {
  /** Mã BIN 6 số của Napas (khác với `bankCode` viết tắt lưu ở `users.bank_code`). */
  bankBin: string;
  accountNumber: string;
  accountName: string;
  /** MoneyString — số nguyên VND, không dấu phân cách (Mục 6.6 spec hệ thống). */
  amount: string;
  /** Đặt vào trường nội dung chuyển khoản, một mình — Phụ lục C: phải ở đầu, ngắn, chỉ A-Z0-9. */
  referenceCode: string;
  city?: string;
}

/**
 * Tag 59/60 chỉ nhận ASCII: dấu tiếng Việt làm độ dài TLV (đếm theo code unit) lệch với byte thật và CRC tính
 * sai bảng mã → app ngân hàng báo mã lỗi. Bỏ dấu (NFD rồi xoá dấu kết hợp — với tiếng Việt là U+0300–U+036F), đ/Đ → D, viết hoa.
 */
function toQrAscii(s: string): string {
  return s
    .normalize('NFD')
    .replace(/\p{Mn}/gu, '')
    .replace(/[đĐ]/g, 'D')
    .toUpperCase();
}

export function buildVietQrPayload(p: BuildVietQrParams): string {
  const beneficiaryBank = tlv('00', p.bankBin) + tlv('01', p.accountNumber);
  const merchantAccountInfo =
    tlv('00', NAPAS_GUID) + tlv('01', beneficiaryBank) + tlv('02', SERVICE_CODE_ACCOUNT_TRANSFER);
  const additionalData = tlv('08', p.referenceCode);

  const payloadWithoutCrc =
    tlv('00', '01') +
    tlv('01', '12') +
    tlv('38', merchantAccountInfo) +
    tlv('53', '704') +
    tlv('54', p.amount) +
    tlv('58', 'VN') +
    tlv('59', toQrAscii(p.accountName).slice(0, 25)) +
    tlv('60', toQrAscii(p.city ?? 'Ha Noi').slice(0, 15)) +
    tlv('62', additionalData) +
    '6304'; // tag + length của chính trường CRC, giá trị tính ngay dưới

  return payloadWithoutCrc + crc16CcittFalse(payloadWithoutCrc);
}

/**
 * Tài khoản người nhận đủ để dựng VietQR, hoặc ném lỗi nghiệp vụ nói rõ vì sao không. Dùng chung cho lúc mở dòng
 * thanh toán QR (`createSelfPay`, chặn trước khi ghi) và lúc sinh mã (`PaymentIntentsService`).
 */
export function qrPayeeAccount(payout: PayoutAccount | null): Omit<BuildVietQrParams, 'amount' | 'referenceCode'> {
  if (!payout) {
    throw new BusinessException(
      PaymentErrorCode.PAYEE_PAYOUT_ACCOUNT_MISSING,
      'Người nhận chưa thiết lập tài khoản nhận tiền'
    );
  }
  const bank = VIETQR_BANKS.find((b) => b.code === payout.bankCode);
  if (!bank) {
    throw new BusinessException(PaymentErrorCode.UNSUPPORTED_BANK, 'Ngân hàng của người nhận chưa được hỗ trợ VietQR');
  }
  return { bankBin: bank.bin, accountNumber: payout.accountNumber, accountName: payout.accountName };
}
