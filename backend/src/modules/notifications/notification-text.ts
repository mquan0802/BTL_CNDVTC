/**
 * "100000" → "100.000đ". Tự cài bằng regex thay vì `toLocaleString('vi-VN')` để kết quả không phụ thuộc
 * bản ICU của Node. Số tiền trong hệ thống là chuỗi `DECIMAL(20,0)` nên không có phần thập phân.
 */
export function formatVnd(amount: string): string {
  return `${amount.replace(/\B(?=(\d{3})+(?!\d))/g, '.')}đ`;
}
