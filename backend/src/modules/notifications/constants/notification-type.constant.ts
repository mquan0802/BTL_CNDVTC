const HOUR = 3_600_000;

/**
 * Danh mục loại thông báo (spec cổng thông báo, Mục 6.6). Là hằng trong mã chứ không phải bảng
 * (QĐ-9): một loại chỉ tồn tại khi có chỗ trong mã phát ra nó, nên bảng loại sẽ chứa toàn dòng chết.
 *
 * `mandatory`: người dùng không tắt được. `ttlMs`: sau thời gian này thì không gửi push nữa (QĐ-6) —
 * dòng hộp thư vẫn còn nguyên.
 */
export const NOTIFICATION_TYPES = {
  DEBT_REMINDER: { mandatory: true, ttlMs: 24 * HOUR },
  SETTLEMENT_AWAITING_CONFIRMATION: { mandatory: false, ttlMs: HOUR },
  SETTLEMENT_CONFIRMED: { mandatory: false, ttlMs: HOUR },
  SETTLEMENT_REJECTED: { mandatory: false, ttlMs: HOUR },
  FRIEND_REQUEST: { mandatory: false, ttlMs: HOUR },
  GROUP_MEMBER_ADDED: { mandatory: false, ttlMs: HOUR },
  // Báo chủ nhóm có người xin vào qua link/QR (nhóm bật duyệt thành viên).
  GROUP_JOIN_REQUEST: { mandatory: false, ttlMs: HOUR },
  EXPENSE_CREATED: { mandatory: false, ttlMs: HOUR },
  EXPENSE_PAID_BY_YOU: { mandatory: false, ttlMs: HOUR },
  // Tắt được có chủ ý: một người sửa nhiều lần sinh nhiều thông báo, người nhận phải có quyền từ chối.
  EXPENSE_UPDATED: { mandatory: false, ttlMs: HOUR },
  // Báo người tạo khi khoản chi đủ đồng thuận / bị từ chối (spec đồng thuận khoản chi).
  EXPENSE_APPROVED: { mandatory: false, ttlMs: HOUR },
  EXPENSE_REJECTED: { mandatory: false, ttlMs: HOUR },
  RECURRING_EXPENSE_DUE: { mandatory: false, ttlMs: HOUR },
  // Báo chủ nhóm khi hệ thống tự tạm dừng một lịch định kỳ vì lỗi nghiệp vụ (thành viên rời nhóm, nhóm lưu trữ…).
  RECURRING_RULE_PAUSED: { mandatory: false, ttlMs: HOUR },
  SYSTEM_ANNOUNCEMENT: { mandatory: false, ttlMs: 7 * 24 * HOUR },
  CREDIT_SHARE_REQUESTED: { mandatory: false, ttlMs: HOUR },
  // Cảnh báo bảo mật (eKYC EK-02): không cho tắt, để kẻ chiếm phiên không âm thầm đổi được tài khoản nhận tiền.
  PAYOUT_ACCOUNT_CHANGED: { mandatory: true, ttlMs: 24 * HOUR }
} as const;

export type NotificationType = keyof typeof NOTIFICATION_TYPES;

export const NOTIFICATION_TYPE_KEYS = Object.keys(NOTIFICATION_TYPES) as NotificationType[];

export const MANDATORY_TYPES: NotificationType[] = NOTIFICATION_TYPE_KEYS.filter(
  (type) => NOTIFICATION_TYPES[type].mandatory
);

export const isMandatory = (type: NotificationType): boolean => NOTIFICATION_TYPES[type].mandatory;

export const ttlMsOf = (type: NotificationType): number => NOTIFICATION_TYPES[type].ttlMs;
