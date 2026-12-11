import { MoneyString, parseMoney } from 'src/common/money';

export type ApprovalDecision = 'PENDING' | 'APPROVED' | 'REJECTED';
export type ApprovalStatus = 'ACTIVE' | 'PENDING_APPROVAL' | 'REJECTED';

/** ĐT-01: người chịu phần lớn hơn 0 và người trả — mỗi người một lần. */
export function requiredApprovers(shares: Record<string, MoneyString>, payerMemberId: string): string[] {
  const sharers = Object.entries(shares)
    .filter(([, amount]) => parseMoney(amount) > 0n)
    .map(([memberId]) => memberId);
  return [...new Set([payerMemberId, ...sharers])];
}

/** ĐT-02: người tạo (nếu nằm trong danh sách) coi như đã đồng thuận. */
export function initialDecisions(
  approvers: string[],
  creatorMemberId: string | null
): Record<string, ApprovalDecision> {
  return Object.fromEntries(approvers.map((id) => [id, id === creatorMemberId ? 'APPROVED' : 'PENDING']));
}

/** ĐT-05: một người từ chối là trả về người tạo; đủ đồng thuận mới tính vào số dư. */
export function deriveStatus(decisions: ApprovalDecision[]): ApprovalStatus {
  if (decisions.includes('REJECTED')) return 'REJECTED';
  if (decisions.includes('PENDING')) return 'PENDING_APPROVAL';
  return 'ACTIVE';
}
