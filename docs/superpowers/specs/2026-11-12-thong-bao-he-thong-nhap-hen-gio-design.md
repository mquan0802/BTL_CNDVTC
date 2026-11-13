# Thiết kế: Thông báo hệ thống — bản nháp và hẹn giờ

**Ngày:** 2026-11-12 · **Trạng thái:** chờ duyệt trước khi viết kế hoạch triển khai
**Mở rộng:** [Cổng thông báo](2026-10-23-cong-thong-bao-design.md) Mục 9.2 (broadcast của admin)

## 1. Bối cảnh

Hôm nay admin chỉ **soạn xong là gửi luôn**: hộp thoại `_BroadcastDialog`
([admin_screen.dart](../../../mobile/lib/features/admin/presentation/admin_screen.dart)) gọi
`POST /admin/notifications/broadcast`, server ghi hộp thư cho mọi người dùng đang hoạt động rồi
xếp hàng push ([`NotificationsService.broadcast`](../../../backend/src/modules/notifications/notifications.service.ts)).
Không lưu lại được gì, không hẹn giờ được.

Cần hai thứ:

1. **Bản nháp** — soạn trước, lưu lại, đến lúc cần thì admin tự bấm "Gửi ngay". Đây là đường
   chính khi cần gửi đúng khoảnh khắc, vì hẹn giờ có độ trễ (Mục 5).
2. **Hẹn giờ** — chọn ngày giờ, hệ thống tự gửi **một lần**.

## 2. Phạm vi

**Có:** lưu / sửa / xoá nháp; hẹn giờ, đổi giờ, bỏ hẹn; gửi ngay từ nháp hoặc từ thông báo đã
hẹn; danh sách ba tab Nháp / Đã hẹn / Đã gửi; chặn gửi trùng khi nhiều bên cùng tác động; số push
thành công / lỗi của mỗi đợt (chụp một lần lúc gửi).

**Không:** lặp lại (hằng ngày/tuần), nhắm theo nhóm người dùng, ảnh/đường dẫn trong thông báo,
huỷ hay thu hồi thông báo đã gửi, nhật ký ai sửa gì.

## 3. Vòng đời

```
Lưu nháp ──► DRAFT ──schedule──► SCHEDULED ──(đến giờ, cron)──► SENT
               │  ◄──unschedule────┘   │
               └──send────────────────┴──send────────────────► SENT
```

| Trạng thái | Sửa tiêu đề/nội dung | Hẹn / đổi giờ | Bỏ hẹn | Gửi ngay | Xoá |
|---|---|---|---|---|---|
| `DRAFT` | ✓ | ✓ | — | ✓ | ✓ |
| `SCHEDULED` | ✓ | ✓ (đổi giờ) | ✓ → `DRAFT` | ✓ | — (bỏ hẹn trước) |
| `SENT` | 409 | 409 | 409 | 409 | 409 |

"Bỏ hẹn" đưa về `DRAFT` nên không cần trạng thái "đã huỷ".

## 4. Dữ liệu

Bảng mới `announcements` (một migration):

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | uuid PK | |
| `title` | varchar(200) | như `notifications.title` |
| `body` | text | DTO giới hạn 2.000 ký tự như broadcast hiện tại |
| `status` | varchar(16) | `CHECK (status IN ('DRAFT','SCHEDULED','SENT'))` |
| `send_at` | timestamptz null | `CHECK ((status = 'SCHEDULED') = (send_at IS NOT NULL) OR status = 'SENT')` — đã hẹn thì phải có giờ |
| `sent_at` | timestamptz null | lúc nhận việc gửi |
| `pushed_count` | int null | tổng `successCount` FCM trả về (Mục 4.1). Ghi **một lần** khi gửi xong |
| `failed_count` | int null | tổng `failureCount`. Ghi cùng lúc với `pushed_count` |
| `created_by` | uuid FK `users` | |
| `created_at`, `updated_at` | timestamptz | |

Chỉ mục một phần `(send_at) WHERE status = 'SCHEDULED'` cho câu quét của cron.

### 4.1 Gửi và đếm push — không ghi bản ghi theo từng lần đẩy

Mục đích: mỗi đợt có **một con số chụp lúc gửi** để admin biết cổng thông báo có chạy tốt không. Sau
đó không cập nhật nữa. Lỗi chi tiết tra trong log.

Thông báo hệ thống **không đi qua dispatcher** và **không tạo dòng `notification_deliveries`** nào.
Các loại thông báo khác (khoản chi, thanh toán…) vẫn đi dispatcher như cũ.

`NotificationsService.broadcast(title, body)` đổi thành gửi thẳng, theo từng mẻ ≤1.000 người dùng
`ACTIVE` (vòng keyset hiện có):

1. **Ghi hộp thư** cho mẻ — `insertChunk` như cũ nhưng **bỏ bước `DELIVERY_SQL`**. Vẫn một dòng
   `notifications` mỗi người: người chưa cài app hoặc tắt push vẫn đọc được tin trong app.
2. **Lấy token** của mẻ: `device_tokens` của những người trong mẻ, trừ người có
   `notification_preferences (channel_key = 'PUSH', type = 'SYSTEM_ANNOUNCEMENT', enabled = false)`.
   Kênh `PUSH` đang tắt trong `notification_channels` hoặc adapter chưa sẵn sàng ⇒ bỏ qua bước 3, log
   một dòng WARN.
3. **Đẩy** bằng `PushAdapter.sendToTokens(messages)` (phương thức mới): cắt ≤500 tin/lệnh
   `messaging.sendEach`, cộng dồn `BatchResponse.successCount` / `failureCount`. Mỗi tin mang
   `data.notificationId` của **chính người nhận** — app cần nó để bấm vào thông báo là đánh dấu đúng
   tin đã đọc — nên dùng `sendEach` chứ không `sendEachForMulticast` (multicast bắt mọi tin cùng nội
   dung). Một lệnh hỏng cả cụm (đứt mạng, 5xx) ⇒ cả cụm tính vào `failed`.
4. **Token chết** (`classifyPushError` → `DEAD_TOKEN`, dùng lại [push-error.ts](../../../backend/src/modules/notifications/push-error.ts))
   xoá khỏi `device_tokens` như dispatcher đang làm. Lỗi khác gộp theo mã rồi log **một dòng mỗi mã**
   (khuôn của dispatcher) — không log từng token.

Kết quả `{pushed, failed}` ghi vào `announcements` một câu `UPDATE` cuối.

**Ý nghĩa con số:**

- `pushed` = số tin **FCM nhận để gửi đi** (*"successfully handed off for sending"* —
  `BatchResponse.successCount` trong `firebase-admin`). Không phải số máy đã hiện thông báo; FCM không
  báo con số đó về server.
- Đếm theo **thiết bị (token)**, không theo người: người có hai máy tính hai.
- Không tính người chưa có token và người tắt thông báo hệ thống — họ vẫn có tin trong hộp thư.

**Đánh đổi so với đi dispatcher (đã chấp nhận):**

- **Không thử lại** khi FCM lỗi tạm thời — tin đó tính `failed` và có dòng log.
- **Không có TTL quá hạn / bỏ qua tin đã đọc** của dispatcher (QĐ-13) — không cần: tin đẩy ngay lúc gửi.
  `android.ttl` vẫn đặt bằng hạn của `SYSTEM_ANNOUNCEMENT` (7 ngày) để máy tắt nguồn bật lại vẫn nhận.

## 5. API (admin)

Controller mới `AdminAnnouncementsController`, cùng `JwtAuthGuard + AdminGuard`, đặt trong module
`notifications`.

| Phương thức | Đường dẫn | Việc |
|---|---|---|
| `GET` | `/admin/announcements?status=` | Danh sách theo trạng thái, tối đa 50, kèm `pushedCount` / `failedCount`. Nháp: mới sửa trước. Đã hẹn: giờ gửi gần trước. Đã gửi: mới gửi trước |
| `POST` | `/admin/announcements` | Tạo nháp `{title, body}` → 201 |
| `PATCH` | `/admin/announcements/:id` | Sửa `{title?, body?}` |
| `DELETE` | `/admin/announcements/:id` | Xoá nháp → 204 |
| `POST` | `/admin/announcements/:id/schedule` | `{sendAt}` — ISO 8601 có múi giờ, phải ở tương lai |
| `POST` | `/admin/announcements/:id/unschedule` | Về nháp |
| `POST` | `/admin/announcements/:id/send` | Gửi ngay → **202** trả thông báo (đã `SENT`, số đếm còn `null`). Việc gửi chạy nền sau khi trả lời — không bắt admin chờ hàng chục lệnh FCM |

Mã lỗi mới trong `NotificationErrorCode`:

- `ANNOUNCEMENT_NOT_FOUND` — 404.
- `ANNOUNCEMENT_ALREADY_SENT` — 409, mọi thao tác lên thông báo đã gửi (kể cả thua cuộc đua ở Mục 6).
- `ANNOUNCEMENT_INVALID_STATE` — 409, thao tác không hợp trạng thái còn lại (xoá thông báo đã hẹn,
  bỏ hẹn một nháp).
- `ANNOUNCEMENT_SEND_AT_PAST` — 400, giờ hẹn không ở tương lai. Thông điệp gợi ý bấm "Gửi ngay".

**Bỏ** `POST /admin/notifications/broadcast` và `BroadcastNotificationDto`: màn soạn chuyển hẳn
sang luồng mới, giữ lại là có hai đường gửi.

**Độ trễ của hẹn giờ:** cron chạy mỗi phút ⇒ thông báo ra muộn tối đa ~1 phút so với `send_at`,
cộng thời gian ghi hộp thư và đẩy push. Render free ngủ thì cron không chạy; khi thức dậy, lượt quét
đầu tiên gửi bù mọi thông báo đã quá giờ. Cần chính xác đến giây thì dùng nháp + "Gửi ngay".

## 6. Chống gửi trùng — cuộc đua giữa các bên

Đây là mục quan trọng nhất của tài liệu. Ca điển hình: admin bấm **"Gửi ngay"** đúng lúc **cron**
quét tới thông báo đã đến giờ. Ngoài ra: hai admin cùng bấm gửi; admin sửa / bỏ hẹn / xoá đúng lúc
cron gửi.

### 6.1 Cơ chế: mọi chuyển trạng thái là một câu `UPDATE` có điều kiện

Không có bước "đọc trạng thái rồi mới quyết". Mỗi thao tác là **một** câu lệnh, điều kiện trạng thái
nằm trong chính `WHERE`:

```sql
-- Cron nhận việc (mọi thông báo đã đến giờ)
UPDATE announcements SET status = 'SENT', sent_at = now(), updated_at = now()
 WHERE status = 'SCHEDULED' AND send_at <= now()
RETURNING id, title, body;

-- Gửi ngay
UPDATE announcements SET status = 'SENT', sent_at = now(), send_at = NULL, updated_at = now()
 WHERE id = $1 AND status IN ('DRAFT', 'SCHEDULED')
RETURNING id, title, body;

-- Sửa / hẹn giờ / bỏ hẹn / xoá: cùng khuôn, WHERE id = $1 AND status IN (<trạng thái được phép>)
```

Postgres ở mức READ COMMITTED (mặc định): hai câu `UPDATE` cùng chạm một hàng thì câu đến sau
**chờ** câu trước commit, rồi **đánh giá lại `WHERE` trên bản mới** của hàng. Trạng thái lúc đó đã là
`SENT` nên câu sau cập nhật **0 dòng**. Không cần khoá ứng dụng, cờ trong bộ nhớ hay `SELECT … FOR
UPDATE`.

Chỉ bên nhận được dòng từ `RETURNING` mới gọi `broadcast()`. Nội dung gửi là `title, body` **trả về
từ chính câu nhận việc** — không đọc lại — nên không thể lẫn nửa cũ nửa mới với một lần sửa chen vào.

### 6.2 Bên thua

Khi `UPDATE` trả 0 dòng, service đọc lại hàng để phân biệt: không có → 404 `ANNOUNCEMENT_NOT_FOUND`;
`SENT` → 409 `ANNOUNCEMENT_ALREADY_SENT`; còn lại → 409 `ANNOUNCEMENT_INVALID_STATE`. Bước đọc lại chỉ
để **chọn mã lỗi**, không quyết định gửi hay không.

- Admin thua cron: app hiện *"Thông báo vừa được gửi theo lịch"*, tải lại danh sách — thông báo
  nằm ở tab Đã gửi. Người dùng cuối nhận **một** lần.
- Cron thua admin: hàng không khớp `WHERE`, không nằm trong `RETURNING` — bỏ qua, không log lỗi.

### 6.3 Ràng buộc bắt buộc khi cài đặt

1. **Câu nhận việc commit trước, rồi mới gửi.** Không bọc nhận việc + `broadcast()` trong một
   transaction: bên thua sẽ bị treo suốt thời gian gửi, và `broadcast()` vốn cố ý không bọc
   transaction (cổng thông báo Mục 9.2).
2. **Đã nhận việc là không gửi lại.** Server chết sau khi nhận việc mà trước khi gửi xong ⇒ hàng ở
   `SENT`, số đếm `null` mãi, một phần người dùng đã nhận. Không tự gửi lại — thà thiếu còn hơn trùng.
   App phân biệt: số đếm `null` và `sent_at` chưa quá 10 phút ⇒ "Đang gửi…"; quá 10 phút ⇒
   "Không có số liệu (gửi bị ngắt)".
3. **Cron dùng `waitForCompletion: true`** như `recurring-rules`, để hai lượt quét trong cùng tiến
   trình không chồng nhau. Nhiều instance thì Mục 6.1 vẫn đúng.

## 7. Cron

`AnnouncementsService.sendDue()` gắn `@Cron('* * * * *', { name: 'announcements', waitForCompletion:
true })`, bọc `try/catch` + log như `RecurringService.scanRecurringRules`. Chạy thêm một lần ở
`onModuleInit` để gửi bù sau khi server thức dậy. Với mỗi dòng nhận được: `broadcast(title, body)` rồi
ghi `pushed_count`, `failed_count`. Một thông báo gửi hỏng không chặn các thông báo khác trong cùng
lượt. "Gửi ngay" chạy đúng hàm gửi này, chỉ khác là chạy nền sau khi trả 202.

## 8. App (mobile)

- **Màn admin:** thẻ "Đẩy thông báo" giữ chỗ, nút đổi thành "Mở" → màn **Thông báo hệ thống**.
- **Màn Thông báo hệ thống** (mới): `TabBar` Nháp / Đã hẹn / Đã gửi, nút "Soạn mới". Mỗi dòng: tiêu đề,
  một dòng nội dung, và tuỳ tab — "Sửa lúc…", "Gửi lúc dd/MM HH:mm", "Đã gửi lúc… · Đẩy thành công N ·
  Lỗi M" (hoặc "Đang gửi…" / "Không có số liệu" theo Mục 6.3). Kéo xuống để làm mới.
- **Màn soạn** (thay `_BroadcastDialog`, toàn màn hình): tiêu đề, nội dung, ba nút **Lưu nháp**,
  **Hẹn giờ…** (`showDatePicker` + `showTimePicker`, như form định kỳ), **Gửi ngay** (hộp xác nhận
  *"Gửi tới tất cả người dùng?"*). Mở lại một nháp / thông báo đã hẹn vào cùng màn này, thêm **Xoá**
  (nháp) hoặc **Bỏ hẹn** (đã hẹn), và hiện giờ đang hẹn. Thông báo đã gửi mở ở chế độ chỉ xem.
- Các nút khoá ngay từ cú bấm đầu (như `_BroadcastDialog` hôm nay). Nhận 409 thì hiện thông điệp ở
  Mục 6.2 và tải lại danh sách.
- "Gửi ngay" trên một bản chưa lưu: tạo nháp rồi gửi (hai lời gọi). Lời gọi thứ hai hỏng thì nội dung
  vẫn còn trong tab Nháp, không mất.
- API gọi qua `AnnouncementsApi` mới trong `features/admin/data/`; bỏ `NotificationsApi.broadcast`.

## 9. Kiểm thử

**Integration trên Neon** (`announcements.integration.spec.ts`, `PushAdapter` thay bằng bản giả đếm
lời gọi):

1. **Gửi ngay đua với cron** — thông báo `SCHEDULED` đã quá giờ; `Promise.all([send(id), sendDue()])`.
   Đúng một bên thắng; bên kia 409 `ANNOUNCEMENT_ALREADY_SENT` hoặc bỏ qua; mỗi người dùng có
   **đúng 1** dòng `notifications` với tiêu đề đó; adapter giả nhận mỗi token **đúng 1** lần. Lặp
   nhiều vòng để tăng cơ hội trúng thứ tự xấu.
2. **Hai lần gửi ngay song song** — một 202, một 409, 1 dòng/người dùng.
3. **Sửa đua với cron** — nội dung trong `notifications` khớp đúng một phiên bản (cũ hoặc mới), và
   nếu sửa thua thì nhận 409.
4. Cron không gửi thông báo chưa tới giờ, không gửi nháp.
5. Bỏ hẹn → `DRAFT`, `send_at = null`; cron không gửi nữa.
6. **Đếm push** — adapter giả trả vài thành công, vài lỗi, một token chết: `pushed_count` /
   `failed_count` đúng; token chết bị xoá; người tắt thông báo hệ thống không bị gửi push nhưng vẫn có
   dòng hộp thư; **không** có dòng `notification_deliveries` nào cho thông báo hệ thống.

**Unit:** 400 giờ hẹn ở quá khứ; 409 sửa / xoá / hẹn thông báo đã gửi; 409 xoá thông báo đã hẹn;
404 id lạ. `PushAdapter.sendToTokens`: cắt ≤500 tin/lệnh, cộng `successCount`/`failureCount`, lệnh
hỏng cả cụm tính hết vào `failed`.

**Widget (mobile, `flutter test -j 1`):** màn danh sách ba tab (cả ba dạng số liệu của tab Đã gửi);
màn soạn — Lưu nháp, Hẹn giờ, Gửi ngay có xác nhận; nhận 409 thì hiện thông điệp và tải lại.
