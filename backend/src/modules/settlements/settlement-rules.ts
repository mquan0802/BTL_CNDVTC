export const SETTLEMENT_STATUSES = ['PENDING', 'AWAITING_CONFIRMATION', 'COMPLETED', 'REJECTED', 'CANCELLED'] as const;
export type SettlementStatus = (typeof SETTLEMENT_STATUSES)[number];

export type SettlementAction = 'MARK_PAID' | 'DECLINE' | 'CANCEL' | 'CONFIRM' | 'COMPLETE';

/** Vai trò của một thành viên đối với một thanh toán cụ thể. */
export type SettlementRole = 'PAYER' | 'PAYEE' | 'CREATOR' | 'SYSTEM';

/**
 * Bằng chứng đứng sau một lần MARK_PAID/COMPLETE — chỉ là nhãn phân loại, không chấm điểm (spec
 * cổng lắng nghe, Phụ lục B: hệ thống cố tình không xây bộ chấm điểm độ khớp giao dịch). Trục A
 * (MARK_PAID) và trục B (COMPLETE) đều có hai nguồn cho cùng một trạng thái đích — tự bấm hay
 * Kotlin tự đọc được thông báo ngân hàng thật — và trước nay không ghi lại chỗ nào (Mục 12.6).
 * Mở để thêm giá trị mới sau này (ví dụ phân tích ảnh bill chuyển khoản do người dùng gửi lên) mà
 * không cần migration: đây là một chuỗi trong `ledger_entries.after_data`, không phải cột riêng.
 */
export const SETTLEMENT_ACTION_SOURCES = ['USER_CLAIM', 'BANK_NOTIFICATION'] as const;
export type SettlementActionSource = (typeof SETTLEMENT_ACTION_SOURCES)[number];

export type TransitionResult =
  { ok: true; to: SettlementStatus } | { ok: false; reason: 'INVALID_TRANSITION' | 'FORBIDDEN' };

interface Rule {
  from: SettlementStatus;
  to: SettlementStatus;
  role: SettlementRole;
}

/** Bảng chuyển trạng thái hợp lệ (spec G1-6, Mục 3). Trạng thái cuối: COMPLETED, REJECTED, CANCELLED. */
const RULES: Record<SettlementAction, Rule[]> = {
  MARK_PAID: [
    { from: 'PENDING', to: 'AWAITING_CONFIRMATION', role: 'PAYER' },
    // Trục A (spec cổng lắng nghe, Mục 9.2): thông báo tiền ra trên máy người trả.
    { from: 'PENDING', to: 'AWAITING_CONFIRMATION', role: 'SYSTEM' }
  ],
  DECLINE: [
    { from: 'PENDING', to: 'REJECTED', role: 'PAYER' },
    { from: 'AWAITING_CONFIRMATION', to: 'REJECTED', role: 'PAYEE' }
  ],
  CANCEL: [
    { from: 'PENDING', to: 'CANCELLED', role: 'CREATOR' },
    { from: 'AWAITING_CONFIRMATION', to: 'CANCELLED', role: 'CREATOR' },
    // Dọn PENDING bỏ dở (mã QR đã hết hạn) khi đối phương cần tạo thanh toán mới cho cặp — QT-18.
    { from: 'PENDING', to: 'CANCELLED', role: 'SYSTEM' }
  ],
  CONFIRM: [{ from: 'AWAITING_CONFIRMATION', to: 'COMPLETED', role: 'PAYEE' }],
  COMPLETE: [
    { from: 'PENDING', to: 'COMPLETED', role: 'SYSTEM' },
    { from: 'AWAITING_CONFIRMATION', to: 'COMPLETED', role: 'SYSTEM' }
  ]
};

/**
 * Kiểm tra một thao tác có hợp lệ với trạng thái hiện tại và vai trò người gọi.
 * Trạng thái sai được báo trước (INVALID_TRANSITION), rồi mới tới quyền (FORBIDDEN).
 */
export function evaluateTransition(
  action: SettlementAction,
  from: SettlementStatus,
  roles: ReadonlySet<SettlementRole>
): TransitionResult {
  const fromState = RULES[action].filter((rule) => rule.from === from);
  if (fromState.length === 0) {
    return { ok: false, reason: 'INVALID_TRANSITION' };
  }
  const allowed = fromState.find((rule) => roles.has(rule.role));
  return allowed ? { ok: true, to: allowed.to } : { ok: false, reason: 'FORBIDDEN' };
}

export function rolesOf(
  settlement: { payerMemberId: string; payeeMemberId: string; createdByMemberId: string },
  memberId: string
): Set<SettlementRole> {
  const roles = new Set<SettlementRole>();
  if (settlement.payerMemberId === memberId) roles.add('PAYER');
  if (settlement.payeeMemberId === memberId) roles.add('PAYEE');
  if (settlement.createdByMemberId === memberId) roles.add('CREATOR');
  return roles;
}

/**
 * QT-17 (Mục 7.5): số tiền tối đa cho một thanh toán/yêu cầu thanh toán —
 * min(nợ ròng của người trả, phần nhóm đang nợ người nhận). Số dư dương nghĩa là
 * nhóm nợ thành viên đó. Giữ bất biến "thanh toán không sinh nghĩa vụ mới".
 */
export function maxPayableAmount(payerBalance: bigint, payeeBalance: bigint): bigint {
  const payerOwes = payerBalance < 0n ? -payerBalance : 0n;
  const payeeIsOwed = payeeBalance > 0n ? payeeBalance : 0n;
  return payerOwes < payeeIsOwed ? payerOwes : payeeIsOwed;
}
