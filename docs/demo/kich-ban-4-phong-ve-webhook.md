# Kịch bản 4: Phòng vệ webhook, sai chữ ký, gửi lặp và đổi giờ

**Chứng minh:** ba lớp phòng vệ của đường nhận thông báo ngân hàng (đặc tả Mục 8.2) hoạt động thật:
1. Sửa một byte trong thân yêu cầu mà giữ nguyên chữ ký → **401**, và yêu cầu giả mạo **vẫn được ghi lại** làm bằng chứng.
2. Gửi lại đúng một yêu cầu hợp lệ cũ → **200** nhưng số dư **không đổi**.
3. Lấy yêu cầu cũ, sửa `X-Timestamp` thành giờ hiện tại → **401** ngay ở lớp chữ ký.

**Cần:** laptop có backend đang chạy, terminal mở ở thư mục `backend`. Không dùng tiền thật.

**Nhóm:** `Phòng vệ webhook`. Hà nợ Khoa 2.000 và đã mở một thanh toán đang chờ. Khoa có một "máy lắng nghe" giả lập tên `Máy demo kịch bản 4`.

## Cách chạy

```bash
cd backend
npm run seed          # dựng lại thanh toán đang chờ (bắt buộc trước mỗi lần diễn)
npm run demo:webhook  # đóng vai máy lắng nghe, gửi 4 yêu cầu qua HTTP thật
```

Script ký yêu cầu đúng như ứng dụng Android, gửi tới backend qua HTTP thật rồi in phản hồi của từng bước. Sai kỳ vọng thì script đánh dấu ✘ và thoát với mã lỗi, nên dùng luôn được để tập dượt.

Diễn với backend đã deploy thì đặt thêm 3 biến:
- `DEMO_API_URL=https://btl-mobile-app.onrender.com/api/v1`
- `LISTENER_MASTER_KEY` phải trùng với giá trị trên server
- `DATABASE_URL` của DB đó, để bước 2 đọc được bằng chứng

## Các bước (script tự chạy, người diễn giải thích)

| # | Script làm gì | Kết quả mong đợi | Nói |
|---|---|---|---|
| 1 | Gửi một thông báo "+2,000VND … BTL……" có chữ ký đúng | `200 {"outcome":"COMPLETED"}`, số dư của Hà từ −2000 về 0 | "Máy lắng nghe ký mỗi yêu cầu bằng khóa riêng của thiết bị: HMAC-SHA256 trên X-Timestamp cộng thân thô." |
| 2 | Sửa `+2,000` thành `+9,000` trong thân, giữ nguyên chữ ký | `401 BAD_SIGNATURE`. Dòng mới trong `webhook_events` có `failure_reason = BAD_SIGNATURE` và văn bản "+9,000VND" | "Kẻ tấn công muốn tăng số tiền, nhưng chỉ đổi một byte là chữ ký sai. Hệ thống không bỏ qua mà vẫn lưu lại yêu cầu giả mạo làm bằng chứng." |
| 3 | Gửi lại y nguyên yêu cầu hợp lệ ở bước 1 | `200 {"outcome":"DUPLICATE"}`, số dư vẫn 0, vẫn đúng 1 thanh toán hoàn tất | "Trả 200 để máy thật thôi gửi lại, nhưng khóa chống trùng ở tầng DB bảo đảm không ghi hai lần." |
| 4 | Lấy yêu cầu cũ, đổi `X-Timestamp` thành giờ hiện tại | `401 BAD_SIGNATURE` | "Chữ ký bao gồm cả dấu thời gian, nên không thể làm mới một yêu cầu cũ để vượt qua ngưỡng 5 phút." |

Cuối cùng script in **"Tất cả các bước đúng như mong đợi."**

## Nếu hỏng

- **"Thanh toán của kịch bản 4 đã xong từ lần chạy trước"**: quên chạy `npm run seed`. Chạy rồi chạy lại script.
- **`Thiếu LISTENER_MASTER_KEY`** hoặc mọi bước đều 401: biến `LISTENER_MASTER_KEY` ở terminal khác với backend. Dùng đúng file `.env` mà backend đang đọc.
- **Không kết nối được backend**: kiểm tra `DEMO_API_URL` và `/api/v1/health`. Vẫn không được thì chiếu video quay sẵn của kịch bản 4.

## Đã kiểm trước

Ngày 03/11/2026, trên backend và Postgres chạy ở máy: cả 4 bước đúng như mong đợi. Đã thử thêm hai tình huống: chạy lại khi chưa seed lại thì script báo lỗi rõ ràng; seed lại rồi chạy tiếp thì vẫn qua.
