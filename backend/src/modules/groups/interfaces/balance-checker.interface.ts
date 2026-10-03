import type { MoneyString } from 'src/common/money';

/**
 * Phá vòng phụ thuộc G1-3 ↔ G1-5: G1-3 cần biết số dư để thực thi QT-07/08/09,
 * nhưng số dư (G1-5) lại cần danh sách thành viên (G1-3). G1-3 chỉ khai
 * interface và tiêm một cài đặt giả; G1-5 thay provider thật khi xong.
 */
export interface BalanceChecker {
  /** Ném lỗi nếu bất kỳ thành viên nào trong nhóm còn số dư khác 0 (QT-09). */
  assertAllZero(groupId: string): Promise<void>;
  /** Ném lỗi nếu thành viên này còn số dư khác 0 (QT-07, QT-08). */
  assertMemberZero(groupId: string, memberId: string): Promise<void>;
  /** Số dư từng thành viên trong nhóm, key = group_member.id. Dương = nhóm đang nợ thành viên đó. */
  getBalances(groupId: string): Promise<Record<string, MoneyString>>;
}

export const BALANCE_CHECKER = Symbol('BALANCE_CHECKER');
