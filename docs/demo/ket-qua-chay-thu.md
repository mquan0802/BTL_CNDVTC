# Kết quả chạy thử kịch bản demo

Mỗi lần chạy thử ghi thêm một dòng. Kịch bản 7 phải có **3 lần trên máy thật ở 3 điều kiện mạng khác nhau** (Wi-Fi, 4G, hotspot).

Mức kiểm:
- **API**: gọi thẳng backend, không qua app
- **Máy ảo**: app thật chạy trên máy ảo Android
- **Máy thật**: điện thoại Android thật

## Tổng hợp

| # | API | Máy ảo | Máy thật | Còn thiếu |
|---|---|---|---|---|
| 1 | ✅ | ✅ (tới bước 4) | ⬜ | Chạy trên máy thật |
| 2 | — | — | — | Chờ G3-5 merge vào `main` |
| 3 | ✅ (đường lui thủ công) | ⬜ | ⬜ | Chuẩn bị tài khoản và quy tắc ngân hàng thật, rồi chạy với tiền thật |
| 4 | ✅ (`npm run demo:webhook`) | không cần | không cần | Chạy với backend đã deploy |
| 5 | ✅ | ⬜ | ⬜ | Chạy trên máy thật |
| 6 | ✅ (đường lui thủ công) | ⬜ | ⬜ | Giống kịch bản 3 |
| 7 | ✅ | ✅ (đủ bước 1–8 và tình huống phụ) | ⬜ ⬜ ⬜ | Chạy 3 lần trên máy thật, 3 điều kiện mạng |

## Nhật ký

| Ngày | Kịch bản | Mức kiểm | Môi trường | Kết quả | Ghi chú |
|---|---|---|---|---|---|
| 03/11/2026 | 1 | API | Backend và Postgres 17 chạy ở máy, DB vừa seed | Đạt | Đúng 3 gợi ý (765.000 / 160.000 / 195.000). Sau khi Dũng chuyển và Bình xác nhận: cả 6 khoản chi `LOCKED`, Dũng 0, Bình +160.000 |
| 03/11/2026 | 1 | Máy ảo | Pixel 7 (Android 16), app debug trỏ backend ở máy | Đạt bước 1–4 | Số dư Bình 925k · An 195k · Chi −355k · Dũng −765k; Kế hoạch thanh toán: "3 chuyển khoản · 1120k", 3 thẻ đúng |
| 03/11/2026 | 3 | API | Như trên | Đạt phần đường lui | Bình chưa có tài khoản nhận tiền thì tạo QR bị chặn `PAYEE_PAYOUT_ACCOUNT_MISSING`; "Tôi đã chuyển khoản" → "Xác nhận đã nhận" hoàn tất đúng |
| 03/11/2026 | 4 | API | Như trên | Đạt 4/4 bước | Hợp lệ → `COMPLETED`; sửa 1 byte → `401 BAD_SIGNATURE` và vẫn ghi bằng chứng; gửi lại → `200 DUPLICATE`, số dư không đổi; đổi `X-Timestamp` → `401`. Đã thử: chạy lại khi chưa seed lại thì báo lỗi rõ ràng; seed lại rồi chạy lại vẫn qua |
| 03/11/2026 | 5 | API | Như trên | Đạt | Sửa số tiền → `400 EXPENSE_LOCKED`; sửa mô tả → 200, nhật ký mới nhất `EXPENSE_UPDATED`; khoản chi bù 20.000 → An −10.000, Chi +10.000 |
| 03/11/2026 | 6 | API | Như trên | Đạt phần đường lui | An mở thanh toán 30.000, hoàn tất thủ công, An về 0; trả tiếp → `400 AMOUNT_EXCEEDS_LIMIT` kèm giải thích |
| 03/11/2026 | 7 | API | Như trên | Đạt | Cùng `Idempotency-Key` gửi 2 lần → 1 khoản chi; máy khác kéo `/changes` thấy khoản mới |
| 03/11/2026 | 7 | Máy ảo | Pixel 7 (Android 16), bật/tắt chế độ máy bay bằng `adb` | Đạt | Ngoại tuyến hiện dải "Ngoại tuyến" và nhãn tạm tính; 2 khoản chi hiện "Chờ đồng bộ"; Kế hoạch thanh toán báo "Cần có mạng để thực hiện". Tắt chế độ máy bay: **máy chủ nhận đủ sau ~23 giây**, số dư khớp An +80.000 · Bình +125.000 · Chi −205.000. Tắt hẳn app khi ngoại tuyến rồi mở lại: đồng bộ đúng 1 lần (~23 giây) |
| 03/11/2026 | `npm run seed` | — | Postgres ở máy | Đạt | Chạy 7 lần, lần nào cũng đúng 8 nhóm, không nhân đôi, dọn sạch bằng chứng webhook của lần diễn trước |

## Phát hiện khi chạy thử

- **Trang chủ hiển thị số viết cứng**: tên "Nguyễn T.Hoài", +800.000đ / +1.250.000đ / −450.000đ và "Đã đồng bộ", kể cả khi đang ngoại tuyến. Nằm ở `mobile/lib/features/home/presentation/home_screen.dart`. Khi diễn nên tránh trang chủ (xem [README](README.md#tránh-khi-diễn)).
- **Nút "Giải quyết nợ"** trong màn nhóm chỉ hiện "Tính năng đang được phát triển".
- **Kế hoạch thanh toán khi ngoại tuyến** ghi "cần 0 giao dịch", dễ hiểu nhầm.
- **Đồng bộ sau khi có mạng mất ~20–25 giây** trên máy ảo, không phải "vài giây". Cần đo lại trên máy thật.
