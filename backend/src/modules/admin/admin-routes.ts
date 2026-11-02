/**
 * Ma trận route quản trị (G2-7.4, Mục 7.10) — MỌI route có `AdminGuard` trong toàn ứng dụng,
 * không chỉ module admin. `admin-routes.spec.ts` so khớp danh sách này với route thật: thêm route
 * admin mà không khai vào đây là test đỏ, buộc người thêm khai route đó ghi vào bảng nào và vì sao.
 *
 * Ràng buộc tuyệt đối: admin chỉ-đọc với dữ liệu tài chính — không sửa khoản chi, không sửa số
 * dư, không xóa nhật ký. Nếu admin sửa được số tiền thì nguyên tắc sổ bất biến (Mục 6) mất hiệu lực.
 */

/** Bảng mang dữ liệu tài chính hoặc bằng chứng của nó. */
export const FINANCIAL_TABLES = [
  'expenses',
  'expense_shares',
  'settlements',
  'payment_intents',
  'ledger_entries',
  'recurring_rules',
  'webhook_events'
] as const;

export interface AdminRouteSpec {
  /** `METHOD /đường-dẫn`, không kèm tiền tố `api/v1`. */
  route: string;
  /** Bảng route này ghi vào — rỗng là chỉ đọc. */
  writes: readonly string[];
  /**
   * Chỉ điền khi `writes` chạm bảng tài chính: vì sao đây không phải admin tự sửa số liệu.
   * Mọi ngoại lệ phải được nhóm duyệt — test liệt kê cứng danh sách được phép.
   */
  financialException?: string;
}

export const ADMIN_ROUTES: readonly AdminRouteSpec[] = [
  // ─── Tài khoản (G2-7.1, G2-7.3) ─────────────────────────────────────────────
  { route: 'GET /admin/users', writes: [] },
  // Thu hồi refresh token cùng giao dịch với việc đổi status.
  { route: 'POST /admin/users/:id/lock', writes: ['users', 'refresh_tokens'] },
  { route: 'POST /admin/users/:id/unlock', writes: ['users'] },
  { route: 'GET /admin/groups', writes: [] },

  // ─── Kênh chia sẻ (Mục 7.2) — cấu hình, không phải dữ liệu tài chính ───────
  { route: 'GET /admin/share-channels', writes: [] },
  { route: 'POST /admin/share-channels', writes: ['share_channels'] },
  { route: 'PATCH /admin/share-channels/:id', writes: ['share_channels'] },

  // ─── Quy tắc ngân hàng (Mục 10.2) — cấu hình biểu thức trích xuất ──────────
  { route: 'GET /admin/bank-rules', writes: [] },
  // Nút "Thử ngay": chạy đủ bước kiểm nhưng không lưu.
  { route: 'POST /admin/bank-rules/dry-run', writes: [] },
  { route: 'POST /admin/bank-rules', writes: ['bank_rules'] },
  { route: 'PATCH /admin/bank-rules/:id', writes: ['bank_rules'] },
  { route: 'GET /admin/bank-rules/:id/failures', writes: [] },
  {
    route: 'POST /admin/bank-rules/:id/reprocess',
    writes: ['webhook_events', 'settlements', 'expenses', 'ledger_entries'],
    financialException:
      'Chạy lại văn bản thông báo ngân hàng ĐÃ LƯU qua đúng đường đối soát của cổng lắng nghe ' +
      '(kịch bản demo 9, bảng rủi ro Mục 14). Admin không nhập số tiền, người nhận hay trạng thái nào: ' +
      'số tiền lấy từ bằng chứng ngân hàng, máy trạng thái thanh toán và khóa dòng chống ghi trùng, ' +
      'nhật ký chỉ được ghi thêm, không sửa hay xóa.'
  }
];
