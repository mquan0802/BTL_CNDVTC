import { Injectable } from '@nestjs/common';
import { DataSource } from 'typeorm';
import type { ChangesResponseDto, ExpenseChangeDto, SettlementChangeDto } from './dto/changes-response.dto';

interface ExpenseRow {
  id: string;
  title: string;
  description: string | null;
  amount: string;
  paid_by_member_id: string;
  created_by: string;
  spent_at: Date;
  status: ExpenseChangeDto['status'];
  revision: string;
  version: number;
  split_type: ExpenseChangeDto['splitType'];
  receipt_url: string | null;
  category_id: string | null;
  updated_at: Date;
  shares: { groupMemberId: string; amount: string }[];
  approvals: ExpenseChangeDto['approvals'];
}

interface SettlementRow {
  id: string;
  payer_member_id: string;
  payee_member_id: string;
  amount: string;
  status: SettlementChangeDto['status'];
  confirmed_at: Date | null;
  revision: string;
}

const EXPENSES_SQL = `
  SELECT e.id, e.title, e.description, e.amount::text AS amount, e.paid_by_member_id, e.created_by,
         e.spent_at, e.status, e.revision, e.version, e.split_type, e.receipt_url, e.category_id, e.updated_at,
         COALESCE(
           json_agg(json_build_object('groupMemberId', s.group_member_id, 'amount', s.amount::text)
                    ORDER BY s.group_member_id) FILTER (WHERE s.id IS NOT NULL),
           '[]'
         ) AS shares,
         -- Truy vấn con riêng: join thẳng vào đây sẽ nhân dòng với shares.
         COALESCE((
           SELECT json_agg(json_build_object('memberId', a.group_member_id, 'decision', a.decision,
                                             'reason', a.reason, 'decidedAt', a.decided_at)
                           ORDER BY a.group_member_id)
             FROM expense_approvals a WHERE a.expense_id = e.id
         ), '[]') AS approvals
  FROM expenses e
  LEFT JOIN expense_shares s ON s.expense_id = e.id
  WHERE e.group_id = $1 AND e.revision > $2 AND e.revision <= $3
  GROUP BY e.id
  ORDER BY e.revision`;

// QĐ-G: máy tự tính số dư ngoại tuyến từ `amount`, nên gửi xuống đúng con số được tính vào số dư.
const SETTLEMENTS_SQL = `
  SELECT id, payer_member_id, payee_member_id, COALESCE(actual_amount, amount)::text AS amount,
         status, confirmed_at, revision
  FROM settlements
  WHERE group_id = $1 AND revision > $2 AND revision <= $3
  ORDER BY revision`;

const WINDOW_SQL = `
  SELECT revision FROM (
    SELECT revision FROM expenses WHERE group_id = $1 AND revision > $2
    UNION ALL
    SELECT revision FROM settlements WHERE group_id = $1 AND revision > $2
  ) r
  ORDER BY revision
  LIMIT $3`;

@Injectable()
export class SyncService {
  constructor(private readonly dataSource: DataSource) {}

  /**
   * Mỗi số revision thuộc đúng một dòng (trigger cấp từng dòng), nên cắt cửa sổ
   * theo số lớn nhất trong `limit` số đầu tiên là chính xác. Mọi truy vấn chạy trong
   * cùng một snapshot REPEATABLE READ để `hasMore` khớp dữ liệu đã trả.
   */
  getChanges(groupId: string, since: number, limit: number): Promise<ChangesResponseDto> {
    return this.dataSource.transaction('REPEATABLE READ', async (m) => {
      const [{ revision: currentRaw }] = await m.query<{ revision: string }[]>(
        `SELECT revision FROM groups WHERE id = $1`,
        [groupId]
      );
      const window = await m.query<{ revision: string }[]>(WINDOW_SQL, [groupId, since, limit]);
      if (window.length === 0) return { expenses: [], settlements: [], revision: since, hasMore: false };

      const upTo = Number(window[window.length - 1].revision);
      const expenseRows = await m.query<ExpenseRow[]>(EXPENSES_SQL, [groupId, since, upTo]);
      const settlementRows = await m.query<SettlementRow[]>(SETTLEMENTS_SQL, [groupId, since, upTo]);

      return {
        expenses: expenseRows.map((r) => ({
          id: r.id,
          title: r.title,
          description: r.description,
          amount: r.amount,
          paidByMemberId: r.paid_by_member_id,
          createdByUserId: r.created_by,
          spentAt: new Date(r.spent_at).toISOString(),
          status: r.status,
          shares: r.shares,
          approvals: r.approvals,
          version: r.version,
          splitType: r.split_type,
          receiptUrl: r.receipt_url,
          categoryId: r.category_id,
          updatedAt: new Date(r.updated_at).toISOString(),
          revision: Number(r.revision)
        })),
        settlements: settlementRows.map((r) => ({
          id: r.id,
          payerMemberId: r.payer_member_id,
          payeeMemberId: r.payee_member_id,
          amount: r.amount,
          status: r.status,
          confirmedAt: r.confirmed_at ? new Date(r.confirmed_at).toISOString() : null,
          revision: Number(r.revision)
        })),
        revision: upTo,
        hasMore: upTo < Number(currentRaw)
      };
    });
  }
}
