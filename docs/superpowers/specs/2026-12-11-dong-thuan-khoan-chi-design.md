# Đồng thuận khoản chi — thiết kế

Ngày: 2026-12-11

## 1. Mục tiêu

Khoản chi mới tạo (hoặc vừa sửa số tiền/cách chia/người trả) chưa được tính vào số dư nhóm, số nợ từng thành viên và chưa thanh toán được cho tới khi **mọi người liên quan đồng thuận**. Ai không đồng thuận phải nhập lý do; khoản chi bị trả về người tạo để sửa hoặc xoá.

## 2. Quy tắc nghiệp vụ

| # | Quy tắc |
|---|---|
| ĐT-01 | **Người cần đồng thuận** = các thành viên có phần chia **lớn hơn 0** (`expense_shares.amount > 0`) ∪ người trả (`paid_by_member_id`), không trùng lặp. |
| ĐT-02 | Người tạo, nếu thuộc tập trên, được ghi sẵn `APPROVED`. Nếu tập trên chỉ gồm người tạo → khoản chi `ACTIVE` ngay. |
| ĐT-03 | Khoản chi `PENDING_APPROVAL` hoặc `REJECTED` **không** tính vào số dư, gợi ý thanh toán, "Bạn cần trả", nợ bạn bè, nhắc nợ, hạn mức thanh toán, thống kê, biểu đồ, tổng chi. |
| ĐT-04 | Người cần đồng thuận được bấm **Đồng thuận** hoặc **Không đồng thuận** khi khoản chi đang `PENDING_APPROVAL` hoặc `REJECTED`. Không đồng thuận bắt buộc nhập lý do (1–500 ký tự). Được đổi ý (từ chối ↔ đồng thuận) chừng nào khoản chi chưa `ACTIVE`. |
| ĐT-05 | Có ít nhất một người từ chối → `REJECTED`. Không còn ai từ chối nhưng còn người chưa trả lời → `PENDING_APPROVAL`. Tất cả `APPROVED` → `ACTIVE`. |
| ĐT-06 | Khoản chi đã `ACTIVE` thì không duyệt/từ chối được nữa. Muốn phản đối, người tạo sửa (ĐT-07) hoặc xoá. |
| ĐT-07 | Người tạo sửa số tiền, cách chia, người chịu hoặc người trả (`touchesBalance`) → xoá hết đồng thuận cũ, áp lại ĐT-01/ĐT-02, khoản chi quay về `PENDING_APPROVAL` (hoặc `ACTIVE` nếu chỉ còn người tạo). Sửa tên, mô tả, danh mục, ảnh → giữ nguyên trạng thái và đồng thuận. |
| ĐT-08 | Người tạo được sửa/xoá khoản chi ở `ACTIVE`, `PENDING_APPROVAL`, `REJECTED` (trước đây xoá chỉ cho `ACTIVE`). `LOCKED` giữ quy tắc cũ. |
| ĐT-09 | Không cho rời nhóm / xoá thành viên khi thành viên đó còn trong tập cần đồng thuận của một khoản chi `PENDING_APPROVAL`/`REJECTED`, hoặc là người tạo khoản đó. Không cho lưu trữ nhóm khi nhóm còn khoản chi `PENDING_APPROVAL`/`REJECTED`. Lỗi `400 UNAPPROVED_EXPENSES_EXIST` (cùng kiểu với `MEMBER_NON_ZERO_BALANCE`). Kiểm tra đặt trong `BalancesService.assertAllZero`/`assertMemberZero` — mọi lối rời/xoá/lưu trữ đều đi qua đó. |
| ĐT-10 | Khoản chi từ chi tiêu định kỳ đi qua cùng quy tắc; người thực hiện (người trả) coi như người tạo. |
| ĐT-11 | Chốt thanh toán chỉ khoá khoản `ACTIVE` (giữ nguyên `lockAllActiveExpenses`). Khoản chờ duyệt vẫn chờ; khi được duyệt sau đó thì trở thành `ACTIVE` và tính vào số dư bình thường. |
| ĐT-12 | Dữ liệu cũ: khoản chi đã có giữ nguyên trạng thái, không sinh dòng đồng thuận. |
| ĐT-13 | Duyệt/từ chối chỉ làm khi có mạng (không vào hàng đợi ngoại tuyến), giống các thao tác phụ thuộc trạng thái nhóm (QT-25). |

## 3. Vòng đời

```
            tạo / sửa tiền                 tất cả đồng thuận
  (mới) ─────────────────► PENDING_APPROVAL ─────────────────► ACTIVE ──chốt TT──► LOCKED
                             │      ▲                            │
                 có người từ chối   │ người từ chối đổi ý         │ sửa tiền/chia/người trả
                             ▼      │                            │
                            REJECTED ◄───────────────────────────┘ (về PENDING_APPROVAL)
                             │
                 người tạo sửa tiền → PENDING_APPROVAL;  xoá → DELETED (từ mọi trạng thái trừ LOCKED)
```

## 4. Hướng kỹ thuật đã chọn

Thêm hai giá trị vào `expenses.status` thay vì cột riêng. Lý do: mọi truy vấn số dư hiện lọc `status IN ('ACTIVE','LOCKED')` (`backend/src/modules/balances/balances.service.ts:173,177`, `mobile/lib/core/offline/cache/group_finance.dart:17-19,104`) nên tự loại khoản chưa duyệt; `GroupSyncEngine._verify` (so số dư máy với server) không lệch. Chỉ các chỗ lọc `!= 'DELETED'` cần sửa.

## 5. Backend

### 5.1 Migration `<ts>-AddExpenseApprovals.ts`

- `expenses`: thay `CHK_expenses_status` thành `status IN ('ACTIVE','LOCKED','DELETED','PENDING_APPROVAL','REJECTED')`.
- Bảng mới `expense_approvals`:
  - `id uuid PK`, `expense_id uuid FK → expenses ON DELETE RESTRICT`, `group_member_id uuid FK → group_members ON DELETE RESTRICT`
  - `decision varchar(10) NOT NULL DEFAULT 'PENDING' CHECK (decision IN ('PENDING','APPROVED','REJECTED'))`
  - `reason varchar(500) NULL`, `decided_at timestamptz NULL`, `created_at timestamptz DEFAULT now()`
  - `UNIQUE (expense_id, group_member_id)`, index `(group_member_id)`.
  - `CHECK (decision <> 'REJECTED' OR reason IS NOT NULL)`.
- `down`: drop bảng, đưa các dòng `PENDING_APPROVAL`/`REJECTED` về `DELETED`, khôi phục CHECK cũ.

### 5.2 Entity / kiểu

- `ExpenseStatus` thêm `'PENDING_APPROVAL' | 'REJECTED'` (`expenses/entities/expense.entity.ts:4`).
- Entity mới `ExpenseApproval` trong `modules/expenses/entities/`.

### 5.3 Logic (trong `ExpensesService`, hàm thuần tách riêng để unit test)

- `approval-rules.ts` (thuần):
  - `requiredApprovers(shareMemberIds, payerMemberId): string[]`
  - `deriveStatus(decisions: Decision[]): 'ACTIVE' | 'PENDING_APPROVAL' | 'REJECTED'` theo ĐT-05.
- `createExpense`: sau `saveShares`, tạo dòng đồng thuận (người tạo `APPROVED`, còn lại `PENDING`), đặt `status = deriveStatus(...)`.
- `updateExpense`: nếu `touchesBalance` → xoá dòng đồng thuận cũ, tạo lại, đặt lại `status`. Không đổi gì nếu chỉ sửa thông tin phụ. Cho phép sửa khi `PENDING_APPROVAL`/`REJECTED`.
- `deleteExpense`: cho phép `ACTIVE | PENDING_APPROVAL | REJECTED`.
- `approveExpense(expenseId, userId)` / `rejectExpense(expenseId, userId, reason)`:
  - `@Transactional`, `lockExpenseForWrite` (khoá dòng), `assertGroupWritable`.
  - Trạng thái phải là `PENDING_APPROVAL`/`REJECTED`, nếu không → `409 EXPENSE_NOT_PENDING`.
  - Người gọi phải có dòng đồng thuận → nếu không `403 NOT_APPROVER`.
  - Cập nhật `decision`, `reason` (xoá lý do khi đồng thuận), `decided_at`.
  - Tính lại `status`; **luôn** `UPDATE expenses SET status=…, updated_at=now()` để trigger `trg_expenses_revision` tăng `revision` (mobile thấy qua `/changes`). **Không** tăng `version` — bản sửa đang xếp hàng của người tạo không bị `VERSION_CONFLICT` oan.
  - Ghi ledger `EXPENSE_APPROVED` / `EXPENSE_REJECTED` (thêm vào `ledger/enums/ledger-entry-type.enum.ts`).
- Kiểm tra ĐT-09: hàm riêng `assertNoUnapproved(groupId, memberId?)` trong `BalancesService`, gọi đầu `assertAllZero`/`assertMemberZero` (người gọi: `groups.service.ts:238,258`, `ownership.service.ts:65`).

### 5.4 API

| Route | Quyền | Body | Trả về |
|---|---|---|---|
| `POST expenses/:id/approve` | thành viên có dòng đồng thuận | — | `ExpenseDetail` |
| `POST expenses/:id/reject` | như trên | `{ reason: string }` (1–500, trim) | `ExpenseDetail` |

- `GET expenses/:id` và payload expense trong `GET groups/:id/changes` thêm `approvals: [{ memberId, decision, reason, decidedAt }]`.
- Cập nhật `route-authorization-matrix.md`.

### 5.5 Các chỗ đọc cần sửa

| Chỗ | Hiện tại | Sửa thành |
|---|---|---|
| `statistics/statistics.service.ts` 177, 218-224, 234 | `Not('DELETED')` | `In(['ACTIVE','LOCKED'])` |
| `expenses.service.ts` `getTotalSpent` 189-196 | `!= DELETED` | `IN ('ACTIVE','LOCKED')` |
| `expenses.service.ts` `listExpenses` 147,156 | `!= DELETED` | giữ (danh sách hiện cả khoản chờ, kèm nhãn) |
| `expenses/search` DTO `statuses` (`search-expenses-query.dto.ts:47`) | `ACTIVE|LOCKED` | thêm `PENDING_APPROVAL|REJECTED` |
| `hidden-groups.service.ts` `listExpenses` 108 | `IN ('ACTIVE','LOCKED')` | thêm 2 trạng thái mới (để thấy và duyệt); nợ vẫn qua `getBalances` nên không đổi |
| `balances.service.ts`, settlements, friend-debt, debt-reminders | `IN ('ACTIVE','LOCKED')` | không đổi |

### 5.6 Thông báo

- Đổi nội dung `EXPENSE_CREATED`, `EXPENSE_PAID_BY_YOU`, `EXPENSE_UPDATED` (khi `touchesBalance`) thành "… cần bạn đồng thuận"; gửi cho mọi người có dòng `PENDING`.
- Thêm 2 loại:
  - `EXPENSE_REJECTED` → người tạo, body có tên người từ chối + lý do.
  - `EXPENSE_APPROVED` → người tạo, khi khoản chi chuyển `ACTIVE` (không gửi nếu `ACTIVE` ngay lúc tạo).
- Cập nhật `notification-type.constant.ts` (13 → 15 loại) và test `notification-type.constant.spec.ts:12-13`.

## 6. Mobile

- **Model**: `ExpenseSummary`/`ExpenseDetail`/`CachedExpense` thêm `approvals`; hàm thuần `myApprovalDecision(expense, myMemberId)`.
- **Tạo/sửa ngoại tuyến**: `outbox_store.dart` `_normalize` (250-251) không gán cứng `'ACTIVE'` nữa mà dùng hàm thuần `localStatusFor(shares, payerMemberId, creatorMemberId)` — cùng quy tắc ĐT-01/ĐT-02. Bản xem trước khi sửa (`touchesBalance`) cũng chuyển `PENDING_APPROVAL`. Vì `computeGroupBalances` đã lọc `ACTIVE|LOCKED`, khoản chờ tự không vào số dư máy.
- **Tổng danh sách**: `expense_filter.dart` `sumAmounts` chỉ cộng `ACTIVE|LOCKED`, khớp `getTotalSpent`.
- **Danh sách khoản chi** (`group_detail_screen.dart` `_ExpenseRow`, ô chip 1109-1116; `debt_book_screen.dart`): nhãn "Chờ đồng thuận" / "Bị từ chối".
- **Chi tiết khoản chi** (`expense_detail_sheet.dart`):
  - Danh sách người cần đồng thuận với trạng thái từng người; lý do từ chối hiện dưới tên.
  - Người có dòng đồng thuận và khoản chi chưa `ACTIVE`: nút **Đồng thuận** / **Không đồng thuận**. Bấm Không đồng thuận → hộp thoại nhập lý do (bắt buộc, tối đa 500 ký tự).
  - Mất mạng → nút vô hiệu kèm chú thích "Cần kết nối mạng".
  - Người tạo khi `REJECTED`: hiện lý do nổi bật + nút Sửa / Xoá.
- **Banner nhóm** (`group_detail_screen.dart` 278-286): "N khoản chi chờ bạn đồng thuận" (chỉ báo, không lọc); dòng tương ứng trong danh sách có nhãn nổi bật "Chờ bạn đồng thuận".
- **Thông báo**: thêm nhãn cho 2 loại mới (`notification_models.dart:119-133`); deep link `expenseId` đã có sẵn. Nhãn ledger mới trong `ledger_tab.dart:151-160`.
- `conflict_rules.dart` không cần đổi: hai trạng thái mới xử lý như `ACTIVE`.

## 7. Kiểm thử

- **Unit (backend)**: `approval-rules.spec.ts` — `requiredApprovers`, `deriveStatus` mọi tổ hợp; người tạo vừa trả vừa chịu duy nhất → `ACTIVE`.
- **Integration (backend)** — chạy trên Neon (= production): **hỏi trước khi chạy migration, revert sau test**.
  - Tạo → số dư không đổi → mọi người duyệt → số dư đổi.
  - Từ chối thiếu lý do → 400; từ chối → `REJECTED`; đổi ý → `PENDING_APPROVAL`/`ACTIVE`.
  - Sửa tiền khi `ACTIVE` → về `PENDING_APPROVAL`, số dư rút lại; sửa tên → giữ `ACTIVE`.
  - Duyệt không tăng `version`, có tăng `revision`.
  - Rời nhóm / lưu trữ nhóm bị chặn khi còn khoản chưa duyệt.
  - Chốt thanh toán không khoá khoản chờ.
- **Mobile** (`flutter test -j 1`): `localStatusFor`, `sumAmounts`, widget test nút đồng thuận/hộp thoại lý do trong `expense_detail_sheet`.

## 8. Tài liệu cần cập nhật

- `docs/superpowers/specs/schema.md` §4.10, bảng mới.
- `docs/trang-thai-nhom-va-khoan-chi.md` §2.2 (sơ đồ + bảng chuyển trạng thái).
- `docs/chuc-nang-he-thong.md` (luồng tạo/sửa khoản chi, số loại thông báo dòng 1007).
- `route-authorization-matrix.md`.

## 9. Ngoài phạm vi

- Tự động đồng thuận sau X ngày; nhắc đồng thuận định kỳ.
- Chủ nhóm duyệt thay hoặc ép duyệt.
- Duyệt/từ chối khi ngoại tuyến.
