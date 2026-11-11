# Hợp đồng giữa backend và mobile

Những định dạng hai phía phải hiểu giống nhau. Đổi định dạng nào ở đây thì phải sửa cả hai phía trong cùng một lần phát hành.

## Tệp trong thư mục

| Tệp | Nội dung |
|---|---|
| `money-fixtures.json` | Bộ ca kiểm thử tiền dùng chung cho `backend` và `mobile` (G0-2) |
| `app-colors.json` | Bảng 8 màu chủ đạo admin được chọn (cài đặt ứng dụng). Backend (`APP_PRIMARY_COLORS`) và mobile (`appPrimaryColors`) mỗi bên giữ một bản, có test so với tệp này |
| `feedback-tags.json` | Nhãn có sẵn của phản hồi người dùng (`key` lưu DB và gửi qua API, `label` để hiển thị). Backend (`FEEDBACK_TAG_KEYS`) và mobile (`feedbackTags`) mỗi bên giữ một bản, có test so với tệp này |

## Deep link

Link chia sẻ ra ngoài là **https** (app chat chỉ cho bấm link http/https), trỏ tới trang trung gian của backend (`AppLinksController`). Trang đó chuyển sang scheme của app `splitmate://app/<loại>/<id>` (Android `intent-filter`, iOS `CFBundleURLSchemes`), Flutter đẩy path `/<loại>/<id>` vào go_router. Scheme không được chứa `_` (RFC 3986) — `group_expense://` cũ không hợp lệ.

| Link chia sẻ | Mở app bằng | Ý nghĩa | Sinh ở | Ứng dụng làm gì khi mở |
|---|---|---|---|---|
| `<PUBLIC_URL>/api/v1/l/friend/<userId>` | `splitmate://app/friend/<userId>` | Liên kết kết bạn cá nhân, tĩnh, không hết hạn | Mobile tự dựng từ `API_BASE_URL` + `userId` của chính mình | `GET /friends/link/:userId` để xem trước, nút "Kết bạn" gọi `POST /friends/requests` |
| `<PUBLIC_URL>/api/v1/l/invite/<token>` | `splitmate://app/invite/<token>` | Lời mời vào nhóm — dùng chung cho deep link và mã QR | Backend trả về (`deepLink`, `qrPayload`) | `GET /invites/:token` để xem trước (không cần đăng nhập), rồi `POST /invites/:token/accept` (bắt buộc đăng nhập) |

`PUBLIC_URL` lấy từ biến môi trường cùng tên, không có thì `RENDER_EXTERNAL_URL` (Render tự đặt). Chưa đăng nhập: app chuyển sang `/login?from=<path>` và quay lại link sau khi đăng nhập.

### Lời mời vào nhóm

- `token` là chuỗi base64url 43 ký tự. Ứng dụng coi nó là chuỗi mờ, không tự phân tích.
- Loại lời mời (`LINK` hay `QR`) **không nằm trong URL** — lấy từ trường `type` của `GET /invites/:token`:
  - `LINK`: hiện nút **"Gửi yêu cầu vào nhóm"**; `accept` trả `{ status: "PENDING", requestId }`. `expiresAt` có thể `null` (vĩnh viễn) — chủ nhóm chọn khi tạo lại link (`POST /groups/:id/invite-link/rotate`, body `{ expiresAt? }`, không truyền = vĩnh viễn).
  - `QR`: hiện nút **"Vào nhóm"** kèm hạn dùng (bắt buộc, tối đa 30 ngày); `accept` trả `{ status: "JOINED", groupId }`.
- Mã QR mã hóa đúng chuỗi `qrPayload`, tức chính link https `<PUBLIC_URL>/api/v1/l/invite/<token>` — camera điện thoại quét được và mở qua trang trung gian.
- Token sai, hết hạn hoặc đã thu hồi: `GET` và `accept` đều trả HTTP 404, `errorCode = "INVITE_INVALID"`. Hiện "Lời mời không còn hiệu lực".
- Chưa đăng nhập mà bấm nút: chuyển tới màn đăng nhập, đăng nhập xong mở lại đúng lời mời và gọi `accept` (Mục 7.2 của đặc tả).
