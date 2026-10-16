/**
 * Danh sách ngân hàng cho bộ chọn ở màn Hồ sơ (tài khoản nhận tiền) và để dựng
 * chuỗi VietQR sau này (xem spec cổng lắng nghe thông báo ngân hàng).
 *
 * `bin` là mã định danh ngân hàng của Napas dùng trong chuẩn VietQR — KHÁC với
 * `code`, chuỗi viết tắt ngắn người dùng chọn và lưu ở `users.bank_code`.
 *
 * Danh sách bất biến, hiếm khi đổi — một hằng số là đủ, không cần bảng hay
 * migration. Thêm ngân hàng thì thêm một dòng.
 *
 * ⚠️ Các mã BIN dưới đây lấy từ trí nhớ, CHƯA đối chiếu với danh sách chính
 * thức của Napas — phải kiểm lại trước khi dùng để sinh QR demo thật.
 */
export interface VietQrBank {
  code: string;
  bin: string;
  name: string;
}

export const VIETQR_BANKS: readonly VietQrBank[] = [
  { code: 'VCB', bin: '970436', name: 'Vietcombank' },
  { code: 'MB', bin: '970422', name: 'MB Bank' },
  { code: 'VPB', bin: '970432', name: 'VPBank' },
  { code: 'TCB', bin: '970407', name: 'Techcombank' },
  { code: 'ACB', bin: '970416', name: 'ACB' },
  { code: 'BIDV', bin: '970418', name: 'BIDV' },
  { code: 'VTB', bin: '970415', name: 'VietinBank' },
  { code: 'AGRI', bin: '970405', name: 'Agribank' },
  { code: 'STB', bin: '970403', name: 'Sacombank' },
  { code: 'TPB', bin: '970423', name: 'TPBank' },
  { code: 'MSB', bin: '970426', name: 'MSB' },
  { code: 'SHB', bin: '970443', name: 'SHB' },
  { code: 'OCB', bin: '970448', name: 'OCB' },
  { code: 'HDB', bin: '970437', name: 'HDBank' },
  { code: 'VIB', bin: '970441', name: 'VIB' }
] as const;

export const VIETQR_BANK_CODES: readonly string[] = VIETQR_BANKS.map((bank) => bank.code);
