# Kịch bản 5: Khoản chi đã khóa và khoản chi bù

**Chứng minh:** khi đã có thanh toán, khoản chi bị khóa (QT-05, QT-16):
- Sửa **số tiền** bị từ chối ở **cả hai lớp**: giao diện không cho sửa, và máy chủ từ chối nếu cố gọi API.
- Sửa **mô tả** vẫn được, và hiện ngay trong nhật ký.
- Con số sai được sửa bằng một **khoản chi bù** có mô tả rõ ràng, không sửa đè lên lịch sử.

**Nhóm:** `Liên hoan cuối kỳ`, gồm An và Chi.

## Dữ liệu có sẵn sau `npm run seed`

| Khoản chi | Số tiền | Người trả | Kiểu chia | Trạng thái |
|---|---:|---|---|---|
| Thuê phòng karaoke | 400.000 | An | Chia đều | Đã khóa |
| Mua nước uống | **120.000** (hóa đơn thật là 100.000) | An | Chia đều | Đã khóa |

Chi đã trả An 260.000 và An đã xác nhận, nên số dư hai người đều bằng 0 và cả hai khoản chi đã khóa.

## Các bước

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 (An) | Nhóm `Liên hoan cuối kỳ` → tab Khoản chi | 2 khoản chi có dấu đã khóa | "Chi đã trả tiền dựa trên các con số này." |
| 2 | Máy 1 | Chạm "Mua nước uống" | Màn "Sửa khoản chi" **không có** phần số tiền và cách chia, chỉ sửa được mô tả, danh mục, ảnh | Lớp 1: giao diện không cho sửa |
| 3 | Swagger | `POST /auth/demo` với `an@demo.test` / `Demo@2026` → **Authorize** bằng `accessToken`. `GET /groups/{id}/expenses` lấy `id` và `version` của "Mua nước uống". `PATCH /expenses/{id}` với `{"amount":"100000","version":<version>}` | **400 `EXPENSE_LOCKED`**: "Khoản chi đã bị khóa — chỉ sửa được mô tả, danh mục và ảnh hóa đơn. Hãy tạo khoản chi mới để bù phần chênh lệch." | Lớp 2: kể cả gọi thẳng API, máy chủ vẫn từ chối |
| 4 | Máy 1 | Trên màn sửa, đổi mô tả thành "Hóa đơn thật là 100.000 — nhập thừa 20.000, đã bù bằng khoản điều chỉnh" → **Lưu thay đổi** | Lưu thành công | |
| 5 | Máy 1 | Tab **Nhật ký** | Dòng mới nhất là sửa khoản chi, thấy mô tả cũ và mới | "Mọi thay đổi đều để lại dấu vết." |
| 6 | Máy 1 | **Thêm khoản chi**: tiêu đề "Điều chỉnh: Mua nước uống nhập thừa 20.000", số tiền 20.000, người trả **Chi**, Chia đều An–Chi → **Lưu khoản chi** | Khoản chi mới, chưa khóa | "Nhập thừa 20.000 tức Chi đã chịu thừa 10.000. Khoản bù trả lại đúng phần đó." |
| 7 | Máy 1 | Tab Số dư | **An −10.000, Chi +10.000** | "Sai được sửa bằng một bút toán mới minh bạch, không xóa dấu vết." |

## Nếu hỏng

- **Swagger không đăng nhập được**: dùng lại một token còn hạn. Access token sống 15 phút, nên lấy token ngay trước khi lên.
- **Bước 3 báo lỗi version** (khóa lạc quan): lấy lại `version` mới nhất bằng `GET /groups/{id}/expenses` rồi gửi lại. Nếu đã làm bước 4 trước thì `version` đã tăng thêm 1.
- **Lỡ làm sai thứ tự**: chạy lại `npm run seed`.

## Đã kiểm trước

Ngày 03/11/2026, chạy qua API:
- Sửa số tiền trả 400 `EXPENSE_LOCKED` đúng thông báo ở trên.
- Sửa mô tả trả 200, dòng nhật ký mới nhất là `EXPENSE_UPDATED`.
- Thêm khoản chi bù xong, số dư An −10.000 và Chi +10.000.
