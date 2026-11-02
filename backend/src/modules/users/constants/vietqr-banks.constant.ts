/**
 * Danh sách ngân hàng cho bộ chọn ở màn Hồ sơ (tài khoản nhận tiền) và để dựng
 * chuỗi VietQR (xem spec cổng lắng nghe thông báo ngân hàng, Mục 4.7).
 *
 * `bin` là mã định danh ngân hàng của Napas dùng trong chuẩn VietQR — KHÁC với
 * `code`, chuỗi viết tắt ngắn người dùng chọn và lưu ở `users.bank_code`.
 *
 * **Nguồn dữ liệu:** sinh từ API công khai `https://api.vietqr.io/v2/banks`
 * (đối chiếu ngày 2026-10-18), chỉ giữ ngân hàng có `transferSupported: 1` —
 * tức chuyển khoản tới số tài khoản bằng VietQR được. Ở thời điểm đối chiếu:
 * 48 trong 76 ngân hàng. `code` lấy đúng mã chính thức của VietQR, không tự
 * đặt, để sau này cần đối chiếu hay lấy logo (`https://api.vietqr.io/img/<code>.png`)
 * thì không phải dịch qua lại.
 *
 * **Vì sao là hằng số chứ không gọi API lúc chạy:** danh sách gần như bất biến
 * (năm đổi một lần), còn sinh mã QR là đường tiền — không nên phụ thuộc một
 * dịch vụ bên thứ ba có thể sập hay đổi hợp đồng. Cần cập nhật thì chạy lại
 * lệnh đối chiếu và sửa file này, có review như mọi thay đổi mã nguồn khác.
 */
export interface VietQrBank {
  code: string;
  bin: string;
  name: string;
}

export const VIETQR_BANKS: readonly VietQrBank[] = [
  { code: 'ABB', bin: '970425', name: 'ABBANK' },
  { code: 'ACB', bin: '970416', name: 'ACB' },
  { code: 'VBA', bin: '970405', name: 'Agribank' },
  { code: 'BAB', bin: '970409', name: 'BacABank' },
  { code: 'BVB', bin: '970438', name: 'BaoVietBank' },
  { code: 'BIDV', bin: '970418', name: 'BIDV' },
  { code: 'CAKE', bin: '546034', name: 'CAKE' },
  { code: 'CBB', bin: '970444', name: 'CBBank' },
  { code: 'CIMB', bin: '422589', name: 'CIMB' },
  { code: 'COOPBANK', bin: '970446', name: 'COOPBANK' },
  { code: 'EIB', bin: '970431', name: 'Eximbank' },
  { code: 'HDB', bin: '970437', name: 'HDBank' },
  { code: 'IVB', bin: '970434', name: 'IndovinaBank' },
  { code: 'KBank', bin: '668888', name: 'KBank' },
  { code: 'KLB', bin: '970452', name: 'KienLongBank' },
  { code: 'KBHCM', bin: '970463', name: 'KookminHCM' },
  { code: 'KBHN', bin: '970462', name: 'KookminHN' },
  { code: 'LPB', bin: '970449', name: 'LPBank' },
  { code: 'MB', bin: '970422', name: 'MBBank' },
  { code: 'MBV', bin: '970414', name: 'MBV' },
  { code: 'momo', bin: '971025', name: 'MoMo' },
  { code: 'MSB', bin: '970426', name: 'MSB' },
  { code: 'MVAS', bin: '971032', name: 'MVAS' },
  { code: 'NAB', bin: '970428', name: 'NamABank' },
  { code: 'NCB', bin: '970419', name: 'NCB' },
  { code: 'OCB', bin: '970448', name: 'OCB' },
  { code: 'PGB', bin: '970430', name: 'PGBank' },
  { code: 'PVCB', bin: '970412', name: 'PVcomBank' },
  { code: 'PVDB', bin: '971133', name: 'PVcomBank Pay' },
  { code: 'STB', bin: '970403', name: 'Sacombank' },
  { code: 'SGICB', bin: '970400', name: 'SaigonBank' },
  { code: 'SCB', bin: '970429', name: 'SCB' },
  { code: 'SEAB', bin: '970440', name: 'SeABank' },
  { code: 'SHB', bin: '970443', name: 'SHB' },
  { code: 'SHBVN', bin: '970424', name: 'ShinhanBank' },
  { code: 'TCB', bin: '970407', name: 'Techcombank' },
  { code: 'TIMO', bin: '963388', name: 'Timo' },
  { code: 'TPB', bin: '970423', name: 'TPBank' },
  { code: 'Ubank', bin: '546035', name: 'Ubank' },
  { code: 'VIB', bin: '970441', name: 'VIB' },
  { code: 'VAB', bin: '970427', name: 'VietABank' },
  { code: 'VIETBANK', bin: '970433', name: 'VietBank' },
  { code: 'VCCB', bin: '970454', name: 'VietCapitalBank' },
  { code: 'VCB', bin: '970436', name: 'Vietcombank' },
  { code: 'ICB', bin: '970415', name: 'VietinBank' },
  { code: 'VPB', bin: '970432', name: 'VPBank' },
  { code: 'WVN', bin: '970457', name: 'Woori' },
  { code: 'ZALOPAY', bin: '971101', name: 'ZaloPay' }
] as const;

export const VIETQR_BANK_CODES: readonly string[] = VIETQR_BANKS.map((bank) => bank.code);
