# Nhắc nợ cá nhân — Thiết kế

**Ngày:** 2026-11-13 · **Làn:** Backend + Mobile · **Nguồn:** trao đổi thiết kế ngày 2026-11-13; thay phần "nút Nhắc nợ của chủ nhóm" trong spec định kỳ & nhắc nợ (`2026-11-10-chi-tieu-dinh-ky-hien-trang.md`, B1 câu 6 và B6).

## 1. Phạm vi

Mọi thành viên bấm **Nhắc nợ** trong nhóm thì thấy danh sách **những người đang nợ chính mình** (có phân trang), chọn một, một số hoặc tất cả, rồi gửi thông báo đẩy theo mẫu có sẵn. Mỗi cặp chủ nợ và người nợ chỉ được nhắc **một lần mỗi ngày** (giờ Việt Nam).

**Thay thế:** nút "Nhắc nợ cả nhóm" chỉ dành cho chủ nhóm (`remindNow`, gửi cho mọi người nợ trong nhóm).

**Giữ nguyên:** lịch nhắc nợ tự động `DEBT_REMINDER` của vòng quét định kỳ (`sendDebtReminders` và bảng `debt_reminder_sends`).

**Ngoài phạm vi:** người nhắc tự viết thêm lời nhắn; chọn giữa nhiều mẫu; hiện tổng số tiền được nợ; nhắc khi ngoại tuyến; lịch sử nhắc trên giao diện.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | "Ai đang nợ tôi" = các dòng `toMemberId = tôi` trong kết quả `suggestSettlements` của cả nhóm | Dùng lại thuật toán gợi ý thanh toán; số tiền nhắc khớp đúng số tiền trên màn Kế hoạch thanh toán. Hệ quả chấp nhận được: người nợ nhóm nhưng được ghép trả cho người khác thì không có trong danh sách của tôi. |
| 2 | Giới hạn theo **cặp** (chủ nợ, người nợ) mỗi ngày, không theo người nợ | Mỗi chủ nợ có quyền đòi phần của mình; người khác nhắc trước không chặn tôi. Một người nợ có thể nhận nhiều tin trong ngày, mỗi chủ nợ một tin. |
| 3 | Bảng riêng `personal_debt_reminders`, khoá chính `(creditor_member_id, debtor_member_id, sent_on)` | `sent_on` là phần "trong ngày" của quy tắc: bỏ đi thì cặp chỉ nhắc được một lần mãi mãi. Cùng kiểu `INSERT ... ON CONFLICT DO NOTHING` với `debt_reminder_sends`, còn giữ lịch sử. Hạn mức cá nhân và lịch tự động không trừ vào nhau. |
| 4 | Backend là nơi quyết định; giao diện chỉ đánh dấu "Đã nhắc hôm nay" | Danh sách trên máy có thể đã cũ (thiết bị khác, người khác, bấm lặp khi mạng chậm). Chỉ khoá chính trong DB chặn được mọi trường hợp. |
| 5 | API gửi **không im lặng**: trả kết quả từng người `sent` / `alreadyReminded` / `notOwing` | Khi danh sách đã cũ, người dùng vẫn được báo đúng sự thật thay vì "Đã gửi" chung chung. |
| 6 | Phân trang **ở máy chủ**, kiểu số trang (`PageNumberPaginationQueryDto`, mặc định 20/trang) | Đúng quy ước API của repo; mỗi lần đổi trang thì cờ "đã nhắc" được làm mới. |
| 7 | "Nhắc tất cả" gửi `{ all: true }`, máy chủ tự tính lại danh sách | Danh sách tính lại mỗi lần gọi nên giữa hai trang có thể trùng hoặc sót người. Gửi danh sách ID đã tải từ máy sẽ bỏ sót người ở các trang chưa mở. |
| 8 | Bỏ nút của chủ nhóm, mọi thành viên dùng chung một màn | Một lối vào duy nhất, ít mã hơn, không có chuyện nhắc hộ khoản nợ của người khác. |

## 3. Backend

### 3.1. Dữ liệu

Migration mới tạo bảng:

```sql
CREATE TABLE personal_debt_reminders (
  creditor_member_id uuid NOT NULL REFERENCES group_members(id),
  debtor_member_id   uuid NOT NULL REFERENCES group_members(id),
  sent_on            date NOT NULL,
  PRIMARY KEY (creditor_member_id, debtor_member_id, sent_on)
);
```

Không có cột `group_id` vì `member_id` vốn đã gắn với một nhóm. Truy vấn "tôi đã nhắc ai hôm nay" (`WHERE creditor_member_id = $1 AND sent_on = $2`) dùng phần đầu của khoá chính, không cần chỉ mục thêm. `sent_on` tính bằng hàm `vietnamDateKey` đang có.

### 3.2. `GET /groups/:id/debtors?page=1&limit=20`

- Quyền: `GroupMembershipGuard`, mọi thành viên đang ở trong nhóm, không yêu cầu vai trò.
- Các bước:
  1. Gọi `BalancesService.getSettlementSuggestions(groupId)`.
  2. Lọc các dòng `toMemberId = membership.id`.
  3. Sắp theo `amount` giảm dần; bằng tiền thì theo `fromMemberId` tăng dần.
  4. `total` = số dòng sau khi lọc; cắt bằng `offset` và `limit`.
  5. Lấy tên và ảnh đại diện của những người trong trang.
  6. Một truy vấn lấy các `debtor_member_id` tôi đã nhắc hôm nay, rồi đánh cờ `remindedToday`.
- Phản hồi:

```json
{
  "items": [
    { "memberId": "…", "displayName": "Hà", "avatarUrl": null, "amount": "500000", "remindedToday": false }
  ],
  "page": 1,
  "limit": 20,
  "total": 12
}
```

### 3.3. `POST /groups/:id/debt-reminders`

Dùng lại đường dẫn cũ. Bỏ `@RequireRole(OWNER)` và đổi body.

- Quyền: `GroupMembershipGuard`; sau đó gọi `assertGroupWritable(groupId)`.
- Body nhận **đúng một** trong hai dạng:
  - `{ "debtorMemberIds": ["…"] }`: từ 1 đến 100 UUID, không trùng nhau;
  - `{ "all": true }`.
- Các bước, trong một giao dịch:
  1. Tính lại danh sách người đang nợ tôi như ở Mục 3.2, bước 1 và 2.
  2. Xác định tập cần xét: với `all` là toàn bộ danh sách; với `debtorMemberIds` thì ID nào **không** có trong danh sách sẽ vào `notOwing`. Nhóm này gồm người đã hết nợ tôi, người ngoài nhóm, và chính tôi.
  3. Chạy `INSERT INTO personal_debt_reminders ... ON CONFLICT DO NOTHING RETURNING debtor_member_id` cho cả tập. Những ID được trả về vào `sent`, phần còn lại vào `alreadyReminded`.
  4. `notifyAfterCommit`: mỗi người trong `sent` nhận một thông báo loại `DEBT_REMINDER` (bắt buộc, sống 24 giờ, như cấu hình hiện có). Thông báo gửi tới `userId` của người nợ và có:
     - tiêu đề: `Nhắc nợ`
     - nội dung: `{Tên chủ nợ} nhắc bạn trả {số tiền, formatVnd} trong nhóm {tên nhóm}.`
     - `data`: `{ type: 'DEBT_REMINDER', groupId }`
- Phản hồi `200`:

```json
{ "sent": ["…"], "alreadyReminded": ["…"], "notOwing": ["…"] }
```

Hai request song song cho cùng một cặp: khoá chính bảo đảm chỉ một request chèn được, request kia thấy người đó ở `alreadyReminded`.

### 3.4. Xoá và giữ

- **Xoá:** `DebtRemindersService.remindNow` và handler cũ `remindDebtors` (204, chỉ chủ nhóm).
- **Giữ:** `sendDebtReminders`, dùng cho lịch tự động, cùng bảng `debt_reminder_sends`.
- **Chỗ đặt mã:** thêm `listDebtors` và `remindDebtors` vào `DebtRemindersService` (module `recurring`); DTO đặt trong `recurring/dto`.

### 3.5. Lỗi

| Tình huống | Phản hồi |
|---|---|
| Body có cả hai trường, hoặc không có trường nào, hoặc mảng rỗng, quá 100 ID, ID trùng, ID không phải UUID | 400 `BAD_REQUEST` (mã mặc định của `AllExceptionsFilter` cho lỗi `ValidationPipe` và `BadRequestException`) |
| Người gọi không phải thành viên đang ở trong nhóm | 403 (guard hiện có) |
| Nhóm đã lưu trữ | Lỗi hiện có của `assertGroupWritable` |
| ID không còn nợ tôi / ngoài nhóm / chính tôi | Không báo lỗi; vào `notOwing` |
| Gửi thông báo đẩy thất bại | Không ảnh hưởng phản hồi; hàng đợi tự thử lại. Dòng đã chèn vẫn giữ, tức là trong ngày đó cặp này đã tính là đã nhắc. |

## 4. Mobile

### 4.1. Lối vào

Nút **Nhắc nợ** ở `group_detail_screen.dart` bỏ điều kiện `group.isOwner`. Bấm nút mở màn mới, thay cho hộp thoại "Nhắc nợ cả nhóm?".

### 4.2. Màn Nhắc nợ (`features/recurring/presentation/debt_reminder_screen.dart`)

```
┌─────────────────────────────────────┐
│ ← Nhắc nợ                           │
│   Nhóm Đà Lạt                       │
├─────────────────────────────────────┤
│ 12 người đang nợ bạn                │
├─────────────────────────────────────┤
│ ☑  (A) Hà              500.000 ₫    │
│ ☐  (A) Minh            320.000 ₫    │
│ ▒  (A) Lan             300.000 ₫    │  ← mờ, ô chọn bị khoá
│      Đã nhắc hôm nay                │
│  ...                                │
├─────────────────────────────────────┤
│   ‹   Trang 1 / 3   ›               │
├─────────────────────────────────────┤
│ [Nhắc tất cả]  [Nhắc 1 người đã chọn]│
└─────────────────────────────────────┘
```

- **Phân trang:** 20 người mỗi trang; nút trước/sau; dòng "Trang x / y", với `y = ceil(total / 20)`.
- **Chọn người:** danh sách đã chọn (tập `memberId`) được giữ khi chuyển trang. Người có `remindedToday` thì mờ, ô chọn bị khoá, có nhãn "Đã nhắc hôm nay". Chọn tối đa 100 người; khi chạm giới hạn thì hiện gợi ý dùng "Nhắc tất cả". Nút gửi ghi "Nhắc N người đã chọn" và bị khoá khi N = 0.
- **Nhắc tất cả:** hộp thoại xác nhận *"Nhắc tất cả {total} người đang nợ bạn? Ai đã được bạn nhắc hôm nay sẽ không bị nhắc lại."*, rồi gửi `{ all: true }`.
- **Sau khi gửi:** hiện câu báo ghép từ những phần khác 0, ví dụ *"Đã gửi 3 người · 1 người đã được nhắc trước đó · 1 người đã hết nợ"*. Sau đó xoá danh sách đã chọn và tải lại trang hiện tại.
- **Trạng thái:**
  - không ai nợ mình: hiện *"Không ai đang nợ bạn trong nhóm này"* và ẩn hai nút;
  - mất mạng (`connectivityStateProvider`): hai nút bị khoá, kèm *"Cần có mạng để nhắc nợ"*;
  - lỗi tải: hiện `userMessage(e)` kèm nút "Thử lại";
  - đang gửi: khoá hai nút.

### 4.3. Tầng dữ liệu

Trong `recurring_service.dart`:
- `listDebtors(groupId, {page})` trả về `DebtorPage { items, page, limit, total }`;
- `remindDebtors(groupId, {List<String>? memberIds, bool all = false})` trả về `RemindResult { sent, alreadyReminded, notOwing }`.

Trang hiện tại và danh sách đã chọn nằm trong state của màn, không lưu xuống bộ nhớ cục bộ.

## 5. Kiểm thử

**Unit test backend** (`debt-reminders.service.spec.ts`, repository giả):
- lọc đúng người nợ tôi; sắp xếp và cắt trang đúng; `total` đúng;
- `remindedToday` khớp với các dòng hôm nay;
- phân loại `sent` / `alreadyReminded` / `notOwing`, gồm cả ID của chính mình và ID ngoài nhóm;
- `{ all: true }` lấy cả người ở các trang khác;
- nội dung thông báo đúng mẫu;
- DTO từ chối body sai (bảng ở Mục 3.5).

**Test tích hợp** (Postgres thật, `npm run test:integration`):
- nhắc lần hai trong ngày rơi vào `alreadyReminded` và không sinh thêm dòng thông báo;
- hai chủ nợ nhắc cùng một người nợ thì cả hai đều vào `sent`;
- sang ngày mới (truyền `now`) thì nhắc lại được;
- hai request song song cùng cặp thì đúng một request vào `sent`;
- thành viên thường gọi được cả hai API.

**Widget test mobile:**
- nút Nhắc nợ hiện với thành viên thường;
- phân trang và nút trước/sau;
- danh sách đã chọn được giữ khi chuyển trang;
- người đã nhắc hôm nay bị khoá;
- câu báo kết quả theo phản hồi;
- trạng thái rỗng và mất mạng.

**Sửa test cũ:** `debt-reminders.service.spec.ts` (`remindNow`), `recurring.controller.spec.ts`, `group_detail_screen_test.dart` (nút chỉ hiện cho chủ nhóm, hộp thoại cũ), `recurring_service_test.dart` (`remindDebtors` cũ).
