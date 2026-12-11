# Lược đồ cơ sở dữ liệu

**Ngày:** 2026-10-04
**Nguồn:** [Đặc tả thiết kế](2026-09-01-quan-ly-chi-tieu-nhom-design.md) Mục 5 (mô hình khái niệm) và Mục 6.6 (biểu diễn tiền)
**Migration:** [`backend/src/database/migrations/`](../../../backend/src/database/migrations/) — 25 file, mỗi bảng/thay đổi một file, timestamp `1757700001000`–`1757700025000` theo đúng thứ tự phụ thuộc khóa ngoại

Tài liệu này là sản phẩm của gói **G0-1** ([kế hoạch Đợt 0](../plans/2026-09-02-dot-0-nen-mong.md)): biến 13 thực thể khái niệm ở Mục 5 của đặc tả thành bảng, cột, ràng buộc và index thật.

---

## 1. Quyết định đã chốt

| Quyết định | Lựa chọn | Lý do |
| --- | --- | --- |
| **Khóa chính** | UUID, sinh bằng `gen_random_uuid()` (cần `CREATE EXTENSION pgcrypto`, bật ở migration đầu tiên) | Thiết bị ngoại tuyến phải sinh id **trước khi** gửi lên máy chủ để hiển thị ngay khoản chi "chờ đồng bộ" (Mục 7.14) — bigint tự tăng không làm được việc này vì id chỉ có sau khi máy chủ ghi xong. |
| **`group_members` có `id` riêng** | Không dùng khóa chính ghép `(group_id, user_id)` | Mọi tính toán tài chính (`expenses`, `expense_shares`, `settlements`) tham chiếu tới bản ghi này chứ không tham chiếu thẳng `users`, nhờ đó người đã rời nhóm vẫn giữ nguyên lịch sử (Mục 5, Mục 7.12). |
| **Đơn vị thời gian** | `timestamptz` cho mọi cột thời gian | Không dùng `timestamp` trần vì client (Flutter) và server có thể ở múi giờ khác nhau; đồng bộ ngoại tuyến (Mục 7.14) cần thời điểm tuyệt đối. |
| **Tiền: `DECIMAL(20, 0)`** | Xem Mục 6.6 của đặc tả | Đã chốt sẵn trong đặc tả (QĐ-7), nhắc lại ở đây vì nó chi phối mọi cột tiền trong lược đồ. |
| **Danh mục khoản chi theo nhóm** | Bảng `expense_categories` riêng, khóa ngoại từ `expenses.category_id`, luôn `NULL` được | Đặc tả không đặc tả bảng chi tiết (Mục 5 cố ý bỏ ngỏ), nhưng Mục 7.9 (biểu đồ phân bổ theo danh mục) và Mục 7.11 (lọc theo danh mục) cần có nơi lưu. Theo nhóm chứ không toàn hệ thống vì mỗi nhóm có nhu cầu phân loại khác nhau. |

---

## 2. Sơ đồ quan hệ thực tế

```mermaid
erDiagram
    USERS ||--o{ REFRESH_TOKENS : "sở hữu"
    USERS ||--o{ FRIENDSHIPS : "user_low_id"
    USERS ||--o{ FRIENDSHIPS : "user_high_id"
    USERS ||--o{ FRIEND_REQUESTS : "gửi"
    USERS ||--o{ FRIEND_REQUESTS : "nhận"
    USERS ||--o{ GROUPS : "tạo"
    USERS ||--o{ GROUP_MEMBERS : "là"
    USERS ||--o{ GROUP_LABELS : "sở hữu"
    USERS ||--o{ EXPENSES : "nhập hộ (created_by)"
    USERS ||--o{ RECURRING_RULES : "tạo"
    USERS ||--o{ IDEMPOTENCY_KEYS : "gửi"

    GROUPS ||--|| GROUP_SETTINGS : "cấu hình"
    GROUPS ||--o{ GROUP_MEMBERS : "gồm"
    GROUPS ||--o{ GROUP_LABEL_MAP : "được gắn"
    GROUP_LABELS ||--o{ GROUP_LABEL_MAP : "gắn vào"
    GROUPS ||--o{ EXPENSE_CATEGORIES : "tự tạo"
    GROUPS ||--o{ EXPENSES : "phát sinh"
    GROUPS ||--o{ SETTLEMENTS : "ghi nhận"
    GROUPS ||--o{ RECURRING_RULES : "định kỳ"
    GROUPS ||--o{ GROUP_INVITES : "mời vào"
    GROUPS ||--o{ GROUP_JOIN_REQUESTS : "yêu cầu vào"
    USERS ||--o{ GROUP_INVITES : "tạo lời mời"
    USERS ||--o{ GROUP_JOIN_REQUESTS : "xin vào"

    EXPENSE_CATEGORIES ||--o{ EXPENSES : "phân loại (tùy chọn)"
    GROUP_MEMBERS ||--o{ EXPENSES : "đã trả (paid_by_member_id)"
    EXPENSES ||--|{ EXPENSE_SHARES : "chia thành"
    GROUP_MEMBERS ||--o{ EXPENSE_SHARES : "chịu phần"

    GROUP_MEMBERS ||--o{ SETTLEMENTS : "trả (payer)"
    GROUP_MEMBERS ||--o{ SETTLEMENTS : "nhận (payee)"
    GROUP_MEMBERS ||--o{ SETTLEMENTS : "tạo (created_by)"
    GROUP_MEMBERS ||--o{ RECURRING_RULES : "phụ trách"
    SETTLEMENTS ||--o| PAYMENT_INTENTS : "đối soát qua"

    LEDGER_ENTRIES {
        uuid id PK
        uuid group_id "không FK — xem Mục 3"
        uuid actor_user_id "không FK"
        varchar action
        varchar target_type
        uuid target_id "không FK, đa hình"
        jsonb before_data
        jsonb after_data
        timestamptz created_at
    }

    WEBHOOK_EVENTS {
        uuid id PK
        varchar idempotency_key UK
        varchar ref_code "không FK — xem Mục 3"
        jsonb raw_payload
        varchar signature
        timestamptz received_at
        timestamptz processed_at
    }
```

`ledger_entries` và `webhook_events` cố ý đứng tách biệt trong sơ đồ — lý do ở Mục 3.

---

## 3. Cố ý không có khóa ngoại

Mặc định trong lược đồ này, mọi bảng tài chính dùng khóa ngoại `ON DELETE RESTRICT` (không cho xóa dây chuyền dữ liệu tiền). Ba ngoại lệ dưới đây bỏ khóa ngoại có chủ đích:

| Cột | Vì sao không có FK |
| --- | --- |
| `ledger_entries.group_id`, `.actor_user_id`, `.target_id` | `target_id` vốn đã đa hình (trỏ tới `expenses`, `settlements`, `group_members`... tùy `target_type`) nên không thể mang khóa ngoại. Bỏ luôn FK ở `group_id`/`actor_user_id` để cả bảng nhất quán một kiểu, thay vì hai cột có ràng buộc còn một cột thì không. Rủi ro ghi sai id được giảm thiểu vì mọi lệnh ghi nhật ký nằm cùng transaction với thao tác nghiệp vụ sinh ra nó, lấy giá trị trực tiếp từ bản ghi vừa ghi chứ không từ đầu vào người dùng. |
| `webhook_events.ref_code` | Bảng này phải ghi được **cả những webhook mang chữ ký sai hoặc `ref_code` không tồn tại** — đúng ba kịch bản demo bắt buộc ở Mục 8.2 của đặc tả (chữ ký sai, lặp lại, phát lại). Nếu là khóa ngoại `NOT NULL`, chính webhook giả mạo cần lưu lại làm bằng chứng lại là cái không ghi xuống được. Đối soát ra đúng `payment_intent`/`settlement` là việc của tầng service khi xử lý, không phải ràng buộc ở tầng lưu trữ. |
| `idempotency_keys.target_id` | Đa hình, cùng lý do với `ledger_entries.target_id`. Riêng `idempotency_keys.user_id` vẫn giữ khóa ngoại vì cột đó luôn gắn với đúng một tài khoản có thật. |

---

## 4. Chi tiết từng bảng

Quy ước chung áp dụng cho mọi bảng, không nhắc lại ở từng dòng: `id uuid PRIMARY KEY DEFAULT gen_random_uuid()`; mọi cột tiền là `DECIMAL(20, 0) NOT NULL CHECK (>= 0)` trừ khi ghi chú khác; mọi cột thời gian là `timestamptz`.

### 4.1 `users`
| Cột | Kiểu | Ghi chú |
| --- | --- | --- |
| email | varchar(255) | `UNIQUE`, `NOT NULL` |
| google_id | varchar(255) | `UNIQUE`, `NULL` |
| password_hash | varchar(255) | `NULL` — chỉ tài khoản demo (Mục 7.1) |
| username | varchar(100) | `NOT NULL` |
| avatar_url | text |  |
| status | varchar(20) | `CHECK IN ('ACTIVE','LOCKED')` |
| bank_code, bank_account_no, bank_account_name | varchar | `NULL` — tài khoản nhận tiền để sinh VietQR (Mục 9.2) |
| created_at, updated_at | timestamptz |  |

### 4.2 `refresh_tokens`
`user_id` → `users` (`CASCADE`) · `token_hash` `UNIQUE` · `expires_at` · `revoked_at` (rotation/thu hồi, QT-14) · index `(user_id)`.

### 4.3 `friendships`
`user_low_id`, `user_high_id` → `users` (`RESTRICT`) · `CHECK (user_low_id < user_high_id)` + `UNIQUE (user_low_id, user_high_id)` — chuẩn hóa cặp để một quan hệ A–B chỉ có đúng một cách lưu · `friend_date`.

### 4.4 `friend_requests`
`sender_id`, `receiver_id` → `users` (`RESTRICT`) · `CHECK (sender_id <> receiver_id)` · `status CHECK IN ('PENDING','ACCEPTED','REJECTED','CANCELLED')` · index `UNIQUE` một phần trên `(LEAST(sender_id,receiver_id), GREATEST(...))  WHERE status='PENDING'` — chặn trùng lời mời bất kể chiều gửi.

### 4.5 `groups`
`name`, `avatar_url` · `currency_code varchar(3) DEFAULT 'VND'` (mã tiền tệ mặc định ISO 4217) · `status CHECK IN ('ACTIVE','ARCHIVED')` (Mục 7.13) · `created_by` → `users` (`RESTRICT`) · `revision bigint NOT NULL DEFAULT 0` — bộ đếm thay đổi của nhóm, do trigger `bump_group_revision()` tăng mỗi khi một dòng `expenses` hoặc `settlements` của nhóm được ghi (gói G3-6, migration `1757700025000`).

### 4.6 `group_members`
`group_id` → `groups`, `user_id` → `users` (cả hai `RESTRICT`) · `role CHECK IN ('OWNER','MEMBER')` · `joined_at`, `left_at` (`NULL` = đang hoạt động) · index `UNIQUE` một phần `(group_id, user_id) WHERE left_at IS NULL` (một tư cách thành viên đang hoạt động mỗi người mỗi nhóm) · index `UNIQUE` một phần `(group_id) WHERE role='OWNER' AND left_at IS NULL` (đúng một chủ nhóm đang hoạt động, QT-20) · index `(group_id)`, `(user_id)`.

### 4.7 `group_labels`
`owner_id` → `users` (`CASCADE` — dữ liệu cá nhân, không phải tài chính) · `title`, `icon`, `color` · `UNIQUE (owner_id, title)`.

### 4.8 `group_label_map`
Khóa chính ghép `(group_label_id, group_id)`, không có cột `id` riêng. `group_label_id` → `group_labels`, `group_id` → `groups` (cả hai `CASCADE`).

### 4.9 `expense_categories`
`group_id` → `groups` (`RESTRICT`) · `name` · `UNIQUE (group_id, name)`.

### 4.10 `expenses`
| Cột | Ghi chú |
| --- | --- |
| group_id | → `groups` (`RESTRICT`) |
| category_id | → `expense_categories` (`SET NULL`), luôn được `NULL` |
| paid_by_member_id | → `group_members` (`RESTRICT`) — **người đã trả tiền**, dùng trong công thức số dư Mục 6.1 |
| created_by | → `users` (`RESTRICT`) — người nhập liệu, khác `paid_by_member_id` khi tạo khoản chi hộ người khác (Mục 7.4) |
| amount | `DECIMAL(20,0) CHECK (>= 0)` |
| currency_code | `varchar(3) NOT NULL DEFAULT 'VND'` — mã tiền tệ ISO 4217 |
| split_type | `CHECK IN ('EQUAL','EXACT','PERCENTAGE','SHARE')` — bốn kiểu chia ở Mục 6.4 |
| status | `CHECK IN ('ACTIVE','LOCKED','DELETED','PENDING_APPROVAL','REJECTED')` — vòng đời Mục 7.4; hai giá trị sau là khoản chi đang chờ đồng thuận / bị từ chối, chưa tính vào số dư (migration `1757700066000`, spec `2026-12-11-dong-thuan-khoan-chi-design.md`) |
| version | `integer NOT NULL DEFAULT 1` — khóa lạc quan (QT-19) |
| revision | `bigint NOT NULL DEFAULT 0` — số `groups.revision` tại lần ghi gần nhất, do trigger gán; dùng cho `GET /groups/:id/changes` (G3-6). Khác `version`: `version` riêng từng khoản chi, `revision` chung cả nhóm |
| spent_at, created_at, updated_at |  |

Index `(group_id, spent_at DESC, id DESC)` — phân trang theo con trỏ (Mục 7.11) · index `(group_id, revision)` — đồng bộ theo phần thay đổi (G3-6).

Trigger `BEFORE INSERT OR UPDATE ... FOR EACH ROW EXECUTE FUNCTION bump_group_revision()` (G3-6).

### 4.11 `expense_shares`
`expense_id` → `expenses`, `group_member_id` → `group_members` (cả hai `RESTRICT`) · `amount CHECK (>= 0)` · `UNIQUE (expense_id, group_member_id)` · index `(expense_id)`, `(group_member_id)`.

### 4.12 `settlements`
| Cột | Ghi chú |
| --- | --- |
| group_id | → `groups` (`RESTRICT`) |
| payer_member_id, payee_member_id, created_by_member_id | → `group_members` (`RESTRICT`) — không trỏ thẳng `users` |
| amount | `CHECK (>= 0)` |
| currency_code | `varchar(3) NOT NULL DEFAULT 'VND'` — mã tiền tệ ISO 4217 |
| payment_method | `CHECK IN ('MANUAL','GATEWAY')` |
| status | `CHECK IN ('PENDING','AWAITING_CONFIRMATION','COMPLETED','REJECTED','CANCELLED')` — `PENDING` dùng chung cho cả thanh toán qua cổng lẫn yêu cầu thanh toán do chủ nợ tạo (Mục 7.5); `AWAITING_CONFIRMATION` là bước giữa của đường thủ công |
| confirmed_at |  |
| revision | `bigint NOT NULL DEFAULT 0` — như `expenses.revision` (G3-6) |

Trigger `bump_group_revision()` như `expenses` (G3-6) · `CHECK (payer_member_id <> payee_member_id)` · index `(group_id, revision)` · index `(group_id, status)` · index `UNIQUE` một phần trên `(group_id, LEAST(payer,payee), GREATEST(payer,payee)) WHERE status='PENDING'` — tối đa một yêu cầu `PENDING` mỗi cặp mỗi nhóm, bất kể chiều (QT-18).

### 4.13 `payment_intents`
`settlement_id` → `settlements` (`RESTRICT`), **`UNIQUE`** — quan hệ 1–1 với `settlements` · `ref_code UNIQUE` · `qr_payload` · `expires_at`.

### 4.14 `webhook_events`
`idempotency_key UNIQUE` (QT-12) · `ref_code` — **không FK**, xem Mục 3 · `raw_payload jsonb` · `signature` · `received_at`, `processed_at` · index `(ref_code)`.

### 4.15 `idempotency_keys`
`key UNIQUE` (QT-23) · `user_id` → `users` (`RESTRICT`) · `target_type` · `target_id` — **không FK**, đa hình.

### 4.16 `ledger_entries`
`group_id`, `actor_user_id`, `target_id` — **không FK nào trong cả bảng**, xem Mục 3 · `action` · `target_type` · `before_data`/`after_data jsonb` · index `(group_id, created_at DESC)`, `(target_type, target_id)`.

### 4.17 `recurring_rules`
`group_id` → `groups`, `payer_member_id` → `group_members`, `created_by` → `users` (đều `RESTRICT`) · `frequency CHECK IN ('DAILY','WEEKLY','MONTHLY','YEARLY')` · `amount` — **`NULL` được** khi `requires_confirmation = true` (dịch vụ biến động, Mục 7.6), `CHECK (amount IS NULL OR amount >= 0)` · `currency_code varchar(3) NOT NULL DEFAULT 'VND'` · `default_split_type CHECK IN ('EQUAL','EXACT','PERCENTAGE','SHARE')` · `requires_confirmation`, `is_active boolean` · `next_run_at`, `last_run_at` · index `(group_id)`, index một phần `(next_run_at) WHERE is_active = true`.

### 4.18 `share_channels` (bổ sung sau G0-1, migration `1757700019000`)
Danh mục kênh chia sẻ liên kết kết bạn do admin cấu hình (Mục 7.2, 7.10) · `key varchar(30) UNIQUE` · `label` · `icon_url text NULL` · `launch_type CHECK IN ('url_template','copy_then_open','system_share')` · `url_template text NULL` · `enabled boolean DEFAULT true` · `sort_order int DEFAULT 0`. Seed sẵn 3 dòng `sms`, `zalo`, `other` trong migration. Không có khóa ngoại — dữ liệu cấu hình, không gắn người dùng hay nhóm.

### 4.19 `group_invites` (bổ sung sau G0-1, gói G2-2)
Lời mời vào nhóm qua deep link hoặc mã QR (Mục 7.2) · `group_id` → `groups`, `created_by` → `users` (cả hai `RESTRICT`) · `type CHECK IN ('LINK','QR')` · `token varchar(64) UNIQUE` — chuỗi ngẫu nhiên, lưu **nguyên bản** (không băm) vì trưởng nhóm cần hiện lại mã QR và thành viên cần lấy lại deep link bất cứ lúc nào · `expires_at` — **`NULL` với `LINK`**, bắt buộc với `QR`: `CHECK (type = 'LINK' OR expires_at IS NOT NULL)` · `revoked_at` (`NULL` = còn hiệu lực) · `created_at` · index `UNIQUE` một phần `(group_id) WHERE type = 'LINK' AND revoked_at IS NULL` — mỗi nhóm đúng một deep link đang dùng · index `(group_id)`.

### 4.20 `group_join_requests` (bổ sung sau G0-1, gói G2-2)
Yêu cầu vào nhóm gửi qua deep link, chờ trưởng nhóm duyệt (Mục 7.2) · `group_id` → `groups`, `user_id` → `users`, `responded_by` → `users` (đều `RESTRICT`; `responded_by` `NULL` khi chưa xử lý) · `status CHECK IN ('PENDING','APPROVED','REJECTED')` · `created_at`, `responded_at` · index `UNIQUE` một phần `(group_id, user_id) WHERE status = 'PENDING'` — mỗi người tối đa một yêu cầu đang chờ mỗi nhóm · index `(group_id, status)`.

### 4.21 `group_settings` (bổ sung sau G0-1, gói quản lý cài đặt nhóm)
Cấu hình nhóm, quan hệ 1–1 với `groups`, tách bảng riêng để mở rộng thêm setting sau này không đụng vào entity nhóm chính · `group_id` → `groups` (`CASCADE`), **là khóa chính, không có cột `id` riêng** · `join_approval varchar(20) NOT NULL DEFAULT 'REQUIRED'` — `CHECK IN ('REQUIRED','AUTO')`; `REQUIRED` = trưởng nhóm duyệt yêu cầu vào nhóm, `AUTO` = tự động thêm; áp dụng chung cho cả lời mời qua deep link lẫn mã QR · `updated_at`. Migration khởi tạo backfill một dòng `group_settings` cho mỗi `groups` đã có sẵn.

### 4.22 `app_settings` (bổ sung sau G0-1, migration `1757700052000`, spec `2026-11-08-admin-app-settings-design.md`)
Cài đặt chung do admin sửa (tên, logo, màu chủ đạo) · **bảng một dòng**: `id smallint` khóa chính, `CHECK (id = 1)` · `app_name varchar(50) NOT NULL DEFAULT 'Quản lý chi tiêu nhóm'` · `logo_url text NULL` · `primary_color varchar(7) NOT NULL DEFAULT '#4CAF50'` — giá trị hợp lệ do DTO kiểm theo `contracts/app-colors.json`, không có CHECK trong DB để thêm màu không cần migration · `updated_at timestamptz`. Migration chèn sẵn dòng `id = 1`. Không có khóa ngoại.

### 4.23 `feedbacks` (bổ sung sau G0-1, migration `1757700053000`, spec `2026-11-08-feedback-design.md`)
Phản hồi và đánh giá người dùng gửi cho admin · `user_id` → `users` (`RESTRICT`) · `rating smallint` `CHECK (rating BETWEEN 1 AND 5)` · `tags text[] NOT NULL DEFAULT '{}'` — mã nhãn, giá trị hợp lệ do DTO kiểm theo `contracts/feedback-tags.json`, không CHECK trong DB · `message varchar(1000) NULL` · `created_at timestamptz(3)` (cursor đi qua `Date` của JS). Index `(created_at DESC, id DESC)`, `(rating, created_at DESC, id DESC)`, `GIN (tags)`.

### 4.24 `expense_approvals` (bổ sung sau G0-1, migration `1757700066000`, spec `2026-12-11-dong-thuan-khoan-chi-design.md`)
Mỗi người cần đồng thuận một khoản chi một dòng (người chịu phần `> 0` và người trả) · `expense_id` → `expenses`, `group_member_id` → `group_members` (cả hai `RESTRICT`) · `decision varchar(10) NOT NULL DEFAULT 'PENDING'` `CHECK IN ('PENDING','APPROVED','REJECTED')` · `reason varchar(500)` — bắt buộc khi `REJECTED` (`CHECK (decision <> 'REJECTED' OR reason IS NOT NULL)`) · `decided_at timestamptz` · `created_at` · `UNIQUE (expense_id, group_member_id)` · index `(group_member_id)`. Sửa tiền/chia/người trả thì xoá hết và sinh lại. Khoản chi tạo trước migration không có dòng nào.

---

## 5. Trạng thái hiện tại

- [x] 25 file migration đã viết (17 bảng gốc của G0-1 + `AddCurrencyCodeToTables`, `share_channels`, `group_invites`, `group_join_requests`, `group_settings` bổ sung sau đó + `WidenSettlementsStatus` và `EnableUnaccentExtension` sửa lỗi/bổ sung + `AddGroupRevision` của G3-6), `tsc --noEmit` và `eslint` sạch.
- [x] Đã chạy thật trên Postgres 17 (container throwaway, cổng 5433 — xem ghi chú cổng bên dưới): `migration:run` tạo đủ bảng từ cơ sở dữ liệu rỗng; `migration:revert` gọi liên tiếp đưa về đúng trạng thái rỗng ban đầu (chỉ còn bảng `migrations` nội bộ của TypeORM).
- [x] Ca `CHECK (amount >= 0)` — `INSERT` một `expense_share` với `amount = -50000` bị từ chối đúng như thiết kế.
- [x] Ca `DECIMAL(20, 0)` làm tròn âm thầm — `UPDATE expenses SET amount = 100000.5` không báo lỗi, giá trị lưu xuống thành `100001`. Đây là bằng chứng lớp chặn ở DTO (QT-24, gói G0-2) là bắt buộc chứ không thừa.
- [x] Entity TypeORM đã viết, đặt theo từng module (`backend/src/modules/**/entities/*.entity.ts`) thay vì gom một chỗ `backend/src/database/entities/**` như dự kiến ban đầu ở G0-1.
- [ ] Chưa họp trình bày lược đồ cho cả nhóm.
- [x] Ba cột `revision` (`groups`, `expenses`, `settlements`), hai index và trigger `bump_group_revision()` của G3-6 đã có migration `1757700025000-AddGroupRevision.ts` (`2026-10-04-g3-6-offline-read-design.md`, Mục 3.1). Migration này hiện chưa commit.
