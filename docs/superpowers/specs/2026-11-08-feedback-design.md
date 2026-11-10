# Phản hồi và đánh giá của người dùng — Thiết kế

**Ngày:** 2026-11-08 · **Làn:** Backend + Mobile · **Nguồn:** yêu cầu người dùng ngày 2026-11-08; mở rộng màn quản trị Mục 7.10 của đặc tả `2026-09-01-quan-ly-chi-tieu-nhom-design.md`.

**Phụ thuộc đã có sẵn:** module `admin` (`AdminGuard`), `CursorPaginationQueryDto` (`common/dto/pagination-query.dto.ts`), `encodeSpentAtCursor`/`decodeSpentAtCursor` (`common/pagination/spent-at-cursor.ts`), mẫu danh sách cursor của hộp thư thông báo (`NotificationInboxService.list`, `NotificationInboxNotifier`), `connectivityStateProvider`, mẫu hợp đồng `contracts/app-colors.json`.

## 1. Phạm vi

- Người dùng gửi phản hồi: **số sao 1–5** (bắt buộc), **0..n nhãn** chọn từ danh sách có sẵn, **lời nhắn** tùy chọn.
- Admin xem kho phản hồi: danh sách mới nhất trước, **phân trang cursor**, **lọc theo số sao** và/hoặc **theo nhãn**, bấm xem toàn văn.

**Ngoài phạm vi:** trạng thái "đã xử lý", admin trả lời người dùng, thống kê (sao trung bình, biểu đồ), sửa/xóa phản hồi, rate limit, gửi khi offline.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | Danh sách nhãn **cố định trong code**, nằm ở `contracts/feedback-tags.json`; backend và mobile mỗi bên giữ một bản, test mỗi phía so với tệp này | Theo mẫu `app-colors.json`. Thêm nhãn là sửa code, không cần màn CRUD. |
| 2 | Nhãn lưu ở **cột `tags text[]`** + chỉ mục GIN, không dùng bảng nối | Nhãn cố định nên không cần bảng riêng; đọc không phải join hay gom nhóm. Lọc bằng `tags @> ARRAY[:tag]`, dùng được GIN. |
| 3 | Mỗi phản hồi **nhiều nhãn**, lời nhắn **tùy chọn** | Người cho 5 sao thường không muốn viết. |
| 4 | Admin **chỉ xem + lọc** | Đủ cho nhu cầu hiện tại (YAGNI). |
| 5 | Người dùng gửi **không giới hạn số lần**, mỗi lần một bản ghi mới; **không có rate limit** | Repo chưa có rate limit chung (`@nestjs/throttler` chưa cài). Chấp nhận cho đồ án; thêm khi gặp spam thật. |
| 6 | Lọc: **mỗi bộ lọc một giá trị**, hai bộ lọc kết hợp bằng AND | Đủ cho câu hỏi "xem các phản hồi 1 sao", "xem các phản hồi Lỗi app". |
| 7 | Cursor theo `(created_at, id)`, **dùng lại** `encode/decodeSpentAtCursor` | Giống hệt hộp thư thông báo; `created_at` là `timestamptz(3)` nên đi qua `Date` không sót dòng. |
| 8 | `user_id NOT NULL`, khóa ngoại `RESTRICT` | Hệ thống không xóa user (chỉ `LOCKED`); mọi khóa ngoại tới `users` trong repo đều `RESTRICT`. |
| 9 | Gửi phản hồi **bắt buộc có mạng** | Không đáng đưa vào hàng đợi ghi offline (G3-7); giống màn cấu hình ngân hàng. |

## 3. Danh sách nhãn

`contracts/feedback-tags.json` — mảng theo thứ tự hiển thị, mỗi phần tử `{ "key": "BUG", "label": "Lỗi app" }`:

| Mã | Tên hiển thị |
|---|---|
| `BUG` | Lỗi app |
| `POOR_UX` | Trải nghiệm chưa tốt |
| `SLOW` | App chạy chậm |
| `FEATURE_REQUEST` | Đề xuất tính năng |
| `PRAISE` | Khen ngợi |
| `OTHER` | Khác |

Mã viết hoa, dạng `[A-Z_]+`. DB lưu mã, không lưu tên hiển thị. Không có CHECK trong DB để thêm nhãn không cần migration — DTO kiểm.

## 4. Backend

### 4.1 Dữ liệu

Migration `1757700053000-CreateFeedbacks.ts`:

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `id` | `uuid` | PK, mặc định `gen_random_uuid()` |
| `user_id` | `uuid` | not null, → `users(id)` `ON DELETE RESTRICT` |
| `rating` | `smallint` | not null, `CHECK (rating BETWEEN 1 AND 5)` |
| `tags` | `text[]` | not null, mặc định `'{}'` |
| `message` | `varchar(1000)` | nullable |
| `created_at` | `timestamptz(3)` | not null, mặc định `now()` |

Chỉ mục:

- `(created_at DESC, id DESC)` — danh sách không lọc.
- `(rating, created_at DESC, id DESC)` — lọc theo sao.
- `GIN (tags)` — lọc theo nhãn.

Cập nhật `docs/superpowers/specs/schema.md` thêm mục `4.23 feedbacks`.

### 4.2 API

Module mới `feedback` (`FeedbackModule`): `FeedbackEntity`, `FeedbackService` (`create(userId, dto)`, `list(query)`), hai controller.

| Phương thức | Đường dẫn | Bảo vệ | Đầu vào | Trả về |
|---|---|---|---|---|
| `POST` | `/feedback` | `JwtAuthGuard` | body `CreateFeedbackDto` | `201`, `FeedbackResponseDto` |
| `GET` | `/admin/feedback` | `JwtAuthGuard + AdminGuard` | query `ListFeedbackQueryDto` | `FeedbackListResponseDto` |

`CreateFeedbackDto`:

- `rating`: số nguyên 1–5, bắt buộc.
- `tags`: mảng tùy chọn (mặc định `[]`), mỗi phần tử thuộc `FEEDBACK_TAG_KEYS`, không trùng lặp (`ArrayUnique`), tối đa bằng số nhãn.
- `message`: chuỗi tùy chọn, cắt khoảng trắng hai đầu, tối đa 1000 ký tự; sau khi cắt mà rỗng thì lưu `null`.

`ListFeedbackQueryDto extends CursorPaginationQueryDto`:

- `rating`: tùy chọn, số nguyên 1–5 (`@Type(() => Number)`).
- `tag`: tùy chọn, thuộc `FEEDBACK_TAG_KEYS`.

`FeedbackResponseDto`: `{ id, rating, tags: string[], message: string | null, createdAt: string, user: { id, username, email } }`.

`FeedbackListResponseDto`: `{ items: FeedbackResponseDto[], nextCursor: string | null }`.

`list`: query builder join `users`, `WHERE` thêm `f.rating = :rating` và/hoặc `f.tags @> ARRAY[:tag]::text[]` nếu có; cursor `(f.createdAt < :at) OR (f.createdAt = :at AND f.id < :id)`; `ORDER BY f.createdAt DESC, f.id DESC`; lấy `limit + 1` dòng để biết còn trang sau — theo đúng `NotificationInboxService.list`. Cursor sai trả 400 `INVALID_CURSOR` (sẵn có trong `decodeSpentAtCursor`).

### 4.3 Test

- Unit: `FEEDBACK_TAGS` khớp `contracts/feedback-tags.json`.
- Unit `CreateFeedbackDto` (class-validator): rating 0/6/2.5/thiếu bị từ chối; nhãn lạ, nhãn trùng bị từ chối; lời nhắn 1001 ký tự bị từ chối; lời nhắn toàn khoảng trắng thành `null`.
- Unit `ListFeedbackQueryDto`: `rating=abc`, `tag=XYZ` bị từ chối.
- Tích hợp (Neon, mức service): tạo một bộ phản hồi mẫu; kiểm lọc theo sao, lọc theo nhãn, kết hợp cả hai; `limit=2` đi hết các trang không trùng không sót và đúng thứ tự mới nhất trước. Test xóa dữ liệu mình tạo khi xong vì DB dùng chung. Chặn 403 cho người không phải admin đã có ở `admin.guard.spec.ts`.

## 5. Mobile

### 5.1 Dữ liệu

`features/feedback/`:

- `domain/feedback.dart`: hằng `feedbackTags` (danh sách `(String key, String label)`), hàm `feedbackTagLabel(key)` (mã lạ thì trả chính mã); model `FeedbackItem` (`id`, `rating`, `tags`, `message`, `createdAt`, `username`, `email`) + `fromJson`; `FeedbackPage` (`items`, `nextCursor`).
- `data/feedback_service.dart`: `submit({rating, tags, message})` gọi `POST /feedback`; `list({rating, tag, cursor})` gọi `GET /admin/feedback`.

### 5.2 Màn gửi phản hồi (người dùng)

- `profile_screen.dart`: thêm mục **"Gửi phản hồi & đánh giá"** (icon `rate_review_outlined`), mở `FeedbackFormScreen`.
- `FeedbackFormScreen`:
  - Hàng 5 ngôi sao bấm chọn (`IconButton`, `Semantics` label "n sao"), bắt buộc.
  - Nhãn dạng `FilterChip`, chọn nhiều.
  - Ô lời nhắn nhiều dòng, `maxLength: 1000`.
  - Nút **"Gửi"**: vô hiệu khi chưa chọn sao, đang gửi, hoặc offline (kèm ghi chú như màn cấu hình ngân hàng). Thành công: SnackBar "Cảm ơn bạn đã góp ý" rồi đóng màn. Lỗi: SnackBar `userMessage(e)`, giữ nguyên dữ liệu đã nhập.

### 5.3 Kho phản hồi (admin)

- `admin_screen.dart`: thêm mục **"Phản hồi người dùng"**, mở `FeedbackInboxScreen`.
- `FeedbackFilter` (`rating?`, `tag?`), `feedbackInboxProvider` = `AsyncNotifierProvider.autoDispose.family<FeedbackInboxNotifier, FeedbackInboxState, FeedbackFilter>` theo mẫu `NotificationInboxNotifier` (`build` tải trang đầu, `loadMore` nối trang sau, có cờ `loadingMore`). Đổi bộ lọc = family key mới = tải lại từ đầu.
- `FeedbackInboxScreen`:
  - Hàng chip lọc sao cuộn ngang: "Tất cả", "1★" … "5★" (`ChoiceChip`).
  - Chip "Nhãn: Tất cả" / "Nhãn: <tên>" mở bottom sheet chọn một nhãn hoặc "Tất cả".
  - Danh sách: còn trang sau thì cuối danh sách có nút **"Tải thêm"** gọi `loadMore` (giống `NotificationsScreen`), đang tải thì thay bằng vòng tải. Danh sách rỗng: "Chưa có phản hồi nào". Kéo xuống để làm mới (`ref.invalidate`). Lỗi `loadMore`: SnackBar.
  - Mỗi thẻ: số sao, chip nhãn, tối đa 3 dòng lời nhắn, `username · email`, thời gian. Bấm mở bottom sheet hiện toàn văn.

### 5.4 Test (chạy `flutter test -j 1`)

- `feedbackTags` khớp `contracts/feedback-tags.json`.
- `FeedbackItem.fromJson`: đủ trường; `message` null; nhãn lạ vẫn giữ.
- Widget `FeedbackFormScreen`: chưa chọn sao thì nút "Gửi" bị vô hiệu; chọn sao thì bật; gửi đúng số sao, nhãn, lời nhắn.
- `FeedbackInboxNotifier`: tải trang đầu đúng bộ lọc; `loadMore` nối trang sau và dừng khi hết `nextCursor`.

## 6. Tài liệu cần sửa

- `contracts/README.md`: thêm dòng `feedback-tags.json` vào bảng tệp.
- `docs/superpowers/specs/schema.md`: thêm bảng `feedbacks`.
