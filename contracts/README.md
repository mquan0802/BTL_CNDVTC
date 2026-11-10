# Hợp đồng giữa backend và mobile

Những định dạng hai phía phải hiểu giống nhau. Đổi định dạng nào ở đây thì phải sửa cả hai phía trong cùng một lần phát hành.

## Tệp trong thư mục

| Tệp | Nội dung |
|---|---|
| `money-fixtures.json` | Bộ ca kiểm thử tiền dùng chung cho `backend` và `mobile` (G0-2) |
| `app-colors.json` | Bảng 8 màu chủ đạo admin được chọn (cài đặt ứng dụng). Backend (`APP_PRIMARY_COLORS`) và mobile (`appPrimaryColors`) mỗi bên giữ một bản, có test so với tệp này |
| `feedback-tags.json` | Nhãn có sẵn của phản hồi người dùng (`key` lưu DB và gửi qua API, `label` để hiển thị). Backend (`FEEDBACK_TAG_KEYS`) và mobile (`feedbackTags`) mỗi bên giữ một bản, có test so với tệp này |

## Deep link

Scheme ứng dụng: `group_expense://`

| Đường dẫn | Ý nghĩa | Sinh ở | Ứng dụng làm gì khi mở |
|---|---|---|---|
| `group_expense://friend/<userId>` | Liên kết kết bạn cá nhân, tĩnh, không hết hạn | Mobile tự dựng từ `userId` của chính mình | `GET /friends/link/:userId` để xem trước, nút "Thêm bạn bè" gọi `POST /friends/requests` |
| `group_expense://group-invite/<token>` | Lời mời vào nhóm — dùng chung cho deep link và mã QR | Backend trả về (`deepLink`, `qrPayload`) | `GET /invites/:token` để xem trước (không cần đăng nhập), rồi `POST /invites/:token/accept` (bắt buộc đăng nhập) |

### Lời mời vào nhóm

- `token` là chuỗi base64url 43 ký tự. Ứng dụng coi nó là chuỗi mờ, không tự phân tích.
- Loại lời mời (`LINK` hay `QR`) **không nằm trong URL** — lấy từ trường `type` của `GET /invites/:token`:
  - `LINK`: hiện nút **"Gửi yêu cầu vào nhóm"**; `accept` trả `{ status: "PENDING", requestId }`. `expiresAt` có thể `null` (vĩnh viễn) — chủ nhóm chọn khi tạo lại link (`POST /groups/:id/invite-link/rotate`, body `{ expiresAt? }`, không truyền = vĩnh viễn).
  - `QR`: hiện nút **"Vào nhóm"** kèm hạn dùng (bắt buộc, tối đa 30 ngày); `accept` trả `{ status: "JOINED", groupId }`.
- Mã QR mã hóa đúng chuỗi `qrPayload`, tức chính URL `group_expense://group-invite/<token>`.
- Token sai, hết hạn hoặc đã thu hồi: `GET` và `accept` đều trả HTTP 404, `errorCode = "INVITE_INVALID"`. Hiện "Lời mời không còn hiệu lực".
- Chưa đăng nhập mà bấm nút: chuyển tới màn đăng nhập, đăng nhập xong mở lại đúng lời mời và gọi `accept` (Mục 7.2 của đặc tả).
