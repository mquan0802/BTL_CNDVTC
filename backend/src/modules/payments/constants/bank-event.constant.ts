/**
 * Giá trị cột `webhook_events.failure_reason` (spec cổng lắng nghe, Mục 4.2, 6.2, 10.2).
 * Bốn giá trị đầu cũng là `errorCode` của phản hồi 401 — máy dựa vào đó để biết làm gì (Mục 12.4):
 * UNKNOWN_DEVICE → tự đăng ký thiết bị mới; BAD_SIGNATURE → tự xin cấp lại khoá; DEVICE_REVOKED
 * (bị chủ động thu hồi) → KHÔNG tự làm gì; STALE_TIMESTAMP → bù giờ theo header Date rồi gửi lại.
 * Ba giá trị cuối không phải lỗi, chỉ là nhãn cho sự kiện đến muộn mà KHÔNG có tiền thêm — ghi log,
 * không cảnh báo (Mục 6.2): PAIRED_DEBIT_EVENT (ca 5), REPOSTED_NOTIFICATION (ca 2 — máy bắn lại đúng
 * thông báo cũ), CONFIRMED_BEFORE_BANK (ca 4 — người nhận bấm xác nhận tay trước khi thông báo về).
 */
export const BankEventFailure = {
  UNKNOWN_DEVICE: 'UNKNOWN_DEVICE',
  DEVICE_REVOKED: 'DEVICE_REVOKED',
  BAD_SIGNATURE: 'BAD_SIGNATURE',
  STALE_TIMESTAMP: 'STALE_TIMESTAMP',
  PARSE_FAILED: 'PARSE_FAILED',
  UNKNOWN_REF_CODE: 'UNKNOWN_REF_CODE',
  NOT_OWNER: 'NOT_OWNER',
  SETTLEMENT_ALREADY_FINAL: 'SETTLEMENT_ALREADY_FINAL',
  PAIRED_DEBIT_EVENT: 'PAIRED_DEBIT_EVENT',
  REPOSTED_NOTIFICATION: 'REPOSTED_NOTIFICATION',
  CONFIRMED_BEFORE_BANK: 'CONFIRMED_BEFORE_BANK'
} as const;
export type BankEventFailure = (typeof BankEventFailure)[keyof typeof BankEventFailure];

/**
 * Kết quả xử lý một sự kiện đã qua ba lớp phòng vệ. PARSE_FAILED, UNKNOWN_REF_CODE, NOT_OWNER
 * thành 422 / 404 / 409; mọi kết quả khác là 200 — kể cả DUPLICATE và SETTLEMENT_ALREADY_FINAL,
 * vì máy đang thử lại và ta muốn nó dừng (Mục 4.2).
 */
export type BankEventOutcome =
  | 'COMPLETED'
  | 'MARKED_PAID'
  | 'ALREADY_AWAITING'
  | 'PAIRED_DEBIT_EVENT'
  | 'SETTLEMENT_ALREADY_FINAL'
  | 'DUPLICATE'
  | 'PARSE_FAILED'
  | 'UNKNOWN_REF_CODE'
  | 'NOT_OWNER';
