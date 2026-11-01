/**
 * Mẫu thông báo MB **GIẢ ĐỊNH** (spec cổng lắng nghe, Mục 2.1.6) — chỉ để test. Dữ liệu thật
 * phải hứng từ máy (Phụ lục A). Hai số trông giống tiền trong cùng chuỗi (`GD` và `SD`) là cố ý:
 * test phải chứng minh parser lấy đúng số giao dịch, không lấy số dư.
 */
export const CREDIT_PATTERN = String.raw`\+([\d.,]+)\s*VND`;
export const DEBIT_PATTERN = String.raw`-([\d.,]+)\s*VND`;

export function creditText(refCode = 'BTL7K3M4X', amount = '2,000'): string {
  return `TK 0123456789|GD: +${amount}VND 16/10/26 14:32|SD: 5,230,000VND|ND: ${refCode} NGUYEN VAN A chuyen tien`;
}

export function debitText(refCode = 'BTL7K3M4X', amount = '2,000'): string {
  return `TK 9876543210|GD: -${amount}VND 16/10/26 14:32|SD: 1,000,000VND|ND: ${refCode} NGUYEN VAN A chuyen tien`;
}
