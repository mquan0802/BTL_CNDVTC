# Sơ đồ ERD — Ứng dụng Quản lý Chi tiêu Nhóm

> Dựa trên 18 file migration trong [migrations/](file:///e:/Tài Liệu Học Tập HVNH/Lập trình di động/Bài Tập/btl/backend/src/database/migrations) và [đặc tả thiết kế](file:///e:/Tài Liệu Học Tập HVNH/Lập trình di động/Bài Tập/btl/docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md).

---

## Sơ đồ tổng quan quan hệ

```mermaid
erDiagram
    users ||--o{ refresh_tokens : "sở hữu"
    users ||--o{ friendships : "user_low"
    users ||--o{ friendships : "user_high"
    users ||--o{ friend_requests : "gửi"
    users ||--o{ friend_requests : "nhận"
    users ||--o{ group_labels : "tự tạo nhãn"
    users ||--o{ group_members : "tham gia nhóm"
    users ||--o{ groups : "created_by"
    users ||--o{ expenses : "created_by"
    users ||--o{ recurring_rules : "created_by"
    users ||--o{ idempotency_keys : "gửi thao tác"

    groups ||--o{ group_members : "gồm"
    groups ||--o{ expense_categories : "danh mục riêng"
    groups ||--o{ expenses : "phát sinh"
    groups ||--o{ settlements : "ghi nhận TT"
    groups ||--o{ recurring_rules : "định kỳ"
    groups ||--o{ ledger_entries : "nhật ký"

    group_labels ||--o{ group_label_map : "gán"
    groups ||--o{ group_label_map : "được gán"

    group_members ||--o{ expense_shares : "chịu phần"
    group_members ||--o{ expenses : "paid_by"
    group_members ||--o{ settlements : "payer"
    group_members ||--o{ settlements : "payee"
    group_members ||--o{ settlements : "created_by_member"
    group_members ||--o{ recurring_rules : "payer"

    expenses ||--|{ expense_shares : "chia thành"
    expense_categories ||--o{ expenses : "phân loại"

    settlements ||--o| payment_intents : "đối soát qua"

    users {
        uuid id PK
        varchar email UK
        varchar google_id UK
        varchar password_hash "NULL - chỉ demo"
        varchar username
        text avatar_url
        varchar status "ACTIVE | LOCKED"
        varchar bank_code
        varchar bank_account_no
        varchar bank_account_name
        timestamptz created_at
        timestamptz updated_at
    }

    refresh_tokens {
        uuid id PK
        uuid user_id FK
        varchar token_hash UK "lưu hash, không lưu thô"
        timestamptz expires_at
        timestamptz revoked_at "NULL = còn hiệu lực"
        timestamptz created_at
    }

    friendships {
        uuid id PK
        uuid user_low_id FK "CHECK: low < high"
        uuid user_high_id FK
        timestamptz friend_date
    }

    friend_requests {
        uuid id PK
        uuid sender_id FK
        uuid receiver_id FK "CHECK: sender <> receiver"
        varchar status "PENDING | ACCEPTED | REJECTED | CANCELLED"
        timestamptz created_at
        timestamptz responded_at
    }

    groups {
        uuid id PK
        varchar name
        text avatar_url
        varchar status "ACTIVE | ARCHIVED"
        varchar currency_code "default VND"
        uuid created_by FK
        timestamptz created_at
        timestamptz updated_at
    }

    group_members {
        uuid id PK "dùng làm FK cho mọi bảng tài chính"
        uuid group_id FK
        uuid user_id FK
        varchar role "OWNER | MEMBER"
        timestamptz joined_at
        timestamptz left_at "NULL = đang hoạt động"
    }

    group_labels {
        uuid id PK
        uuid owner_id FK "chỉ owner nhìn thấy"
        varchar title
        varchar icon
        varchar color
        timestamptz created_at
    }

    group_label_map {
        uuid group_label_id PK_FK
        uuid group_id PK_FK
        timestamptz created_at
    }

    expense_categories {
        uuid id PK
        uuid group_id FK
        varchar name "UK: group_id + name"
        timestamptz created_at
    }

    expenses {
        uuid id PK
        uuid group_id FK
        varchar title
        text description
        uuid category_id FK "nullable"
        uuid paid_by_member_id FK "trỏ group_members"
        uuid created_by FK "trỏ users"
        decimal_20_0 amount "CHECK >= 0"
        varchar split_type "EQUAL | EXACT | PERCENTAGE | SHARE"
        text receipt_url
        varchar status "ACTIVE | LOCKED | DELETED"
        integer version "khóa lạc quan, default 1"
        varchar currency_code "default VND"
        timestamptz spent_at
        timestamptz created_at
        timestamptz updated_at
    }

    expense_shares {
        uuid id PK
        uuid expense_id FK "UK: expense_id + group_member_id"
        uuid group_member_id FK
        decimal_20_0 amount "CHECK >= 0"
    }

    settlements {
        uuid id PK
        uuid group_id FK
        uuid payer_member_id FK "CHECK: payer <> payee"
        uuid payee_member_id FK
        decimal_20_0 amount "CHECK >= 0"
        varchar payment_method "MANUAL | GATEWAY"
        varchar status "PENDING | AWAITING_CONFIRMATION | COMPLETED | REJECTED | CANCELLED"
        uuid created_by_member_id FK
        varchar currency_code "default VND"
        timestamptz confirmed_at
        timestamptz created_at
    }

    payment_intents {
        uuid id PK
        uuid settlement_id FK "UK; 1-1 với settlement"
        varchar ref_code UK "mã tham chiếu VietQR"
        text qr_payload
        timestamptz expires_at
        timestamptz created_at
    }

    webhook_events {
        uuid id PK
        varchar idempotency_key UK "chống xử lý trùng"
        varchar ref_code "không FK - ghi cả webhook giả mạo"
        jsonb raw_payload
        varchar signature
        timestamptz received_at
        timestamptz processed_at
    }

    idempotency_keys {
        uuid id PK
        varchar key UK "chống trùng thao tác offline"
        uuid user_id FK
        varchar target_type "đa hình"
        uuid target_id "không FK"
        timestamptz created_at
    }

    ledger_entries {
        uuid id PK
        uuid group_id "không FK - chủ đích"
        uuid actor_user_id "không FK - chủ đích"
        varchar action
        varchar target_type "đa hình"
        uuid target_id "không FK"
        jsonb before_data
        jsonb after_data
        timestamptz created_at
    }

    recurring_rules {
        uuid id PK
        uuid group_id FK
        varchar title
        varchar frequency "DAILY | WEEKLY | MONTHLY | YEARLY"
        decimal_20_0 amount "nullable - dịch vụ biến động"
        varchar default_split_type "EQUAL | EXACT | PERCENTAGE | SHARE"
        uuid payer_member_id FK
        boolean requires_confirmation "default true"
        boolean is_active "default true"
        varchar currency_code "default VND"
        timestamptz next_run_at
        timestamptz last_run_at
        uuid created_by FK
        timestamptz created_at
    }
```

---

## Phân nhóm theo nghiệp vụ

### 🔐 Xác thực & Người dùng

| Bảng             | Mục đích                                          |
| ---------------- | ------------------------------------------------- |
| `users`          | Tài khoản đăng nhập (Google / demo email)         |
| `refresh_tokens` | Token phiên, lưu hash, hỗ trợ xoay vòng & thu hồi |

### 👥 Quan hệ xã hội

| Bảng              | Mục đích                                             |
| ----------------- | ---------------------------------------------------- |
| `friendships`     | Bạn bè hai chiều đã chấp nhận (chuẩn hóa low < high) |
| `friend_requests` | Lời mời kết bạn đang chờ/đã xử lý                    |

### 📋 Nhóm & Thành viên

| Bảng                 | Mục đích                                                        |
| -------------------- | --------------------------------------------------------------- |
| `groups`             | Nhóm chi tiêu (ACTIVE / ARCHIVED)                               |
| `group_members`      | Tư cách thành viên — **mọi bảng tài chính tham chiếu bảng này** |
| `group_labels`       | Nhãn phân loại nhóm (riêng tư từng người)                       |
| `group_label_map`    | Bảng nối N-N: nhãn ↔ nhóm                                       |
| `expense_categories` | Danh mục khoản chi theo nhóm                                    |

### 💰 Lõi tài chính

| Bảng             | Mục đích                                                                   |
| ---------------- | -------------------------------------------------------------------------- |
| `expenses`       | Khoản chi với khóa lạc quan (`version`) và vòng đời 3 trạng thái           |
| `expense_shares` | Phần chia của từng thành viên (Σ = amount)                                 |
| `settlements`    | Thanh toán + yêu cầu thanh toán (dùng chung bảng, phân biệt bằng `status`) |

### 🔄 Cổng thanh toán giả lập

| Bảng              | Mục đích                                                           |
| ----------------- | ------------------------------------------------------------------ |
| `payment_intents` | QR VietQR + mã tham chiếu để đối soát webhook (1-1 với settlement) |
| `webhook_events`  | Nhật ký thô mọi webhook (kể cả giả mạo)                            |

### 📝 Nhật ký & Chống trùng

| Bảng               | Mục đích                                                        |
| ------------------ | --------------------------------------------------------------- |
| `ledger_entries`   | Sổ bất biến (chỉ INSERT), không FK — ghi mọi thao tác tài chính |
| `idempotency_keys` | Chống trùng thao tác từ hàng đợi offline mobile                 |

### 🔁 Chi tiêu định kỳ

| Bảng              | Mục đích                                    |
| ----------------- | ------------------------------------------- |
| `recurring_rules` | Quy tắc sinh khoản chi tự động/cần xác nhận |

---

## Các ràng buộc đặc biệt đáng chú ý

| Ràng buộc                                               | Bảng                                        | Giải thích                                                    |
| ------------------------------------------------------- | ------------------------------------------- | ------------------------------------------------------------- |
| Partial UNIQUE `WHERE left_at IS NULL`                  | `group_members`                             | Một người chỉ có 1 tư cách đang hoạt động trong 1 nhóm        |
| Partial UNIQUE `WHERE role='OWNER' AND left_at IS NULL` | `group_members`                             | Mỗi nhóm chỉ có đúng 1 chủ nhóm                               |
| `CHECK (user_low_id < user_high_id)`                    | `friendships`                               | Chuẩn hóa cặp bạn bè, chặn trùng hai chiều                    |
| Partial UNIQUE `LEAST/GREATEST WHERE status='PENDING'`  | `friend_requests`                           | Chặn trùng lời mời không phân biệt chiều                      |
| Partial UNIQUE `LEAST/GREATEST WHERE status='PENDING'`  | `settlements`                               | Mỗi cặp thành viên tối đa 1 yêu cầu PENDING (QT-18)           |
| `CHECK (amount >= 0)`                                   | `expenses`, `expense_shares`, `settlements` | Mọi số tiền không âm (QĐ-3)                                   |
| `DECIMAL(20, 0)`                                        | Mọi cột tiền                                | Số nguyên VND chính xác tuyệt đối, DTO chặn thập phân (QT-24) |
| `CHECK (payer <> payee)`                                | `settlements`                               | Không tự thanh toán cho mình                                  |
| Không có FK                                             | `ledger_entries`, `webhook_events`          | Chủ đích — cho phép ghi cả dữ liệu không hợp lệ               |

---

## Ghi chú quan trọng

> [!IMPORTANT]
> **Số dư không có bảng riêng.** Số dư là hàm thuần túy tính lại từ `expenses`, `expense_shares` và `settlements` mỗi khi cần (Mục 6.1). Cache ở Redis, không lưu vào cơ sở dữ liệu.

> [!IMPORTANT]
> **Gợi ý thanh toán không lưu.** Tính lại mỗi lần mở màn hình bằng thuật toán netting (Mục 6.5).

> [!NOTE]
> Tổng cộng **15 bảng chính** + 1 migration bổ sung `currency_code`. Tất cả khóa chính là `uuid` sinh bằng `gen_random_uuid()` (extension `pgcrypto`).
