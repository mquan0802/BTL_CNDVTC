# Kịch bản demo buổi bảo vệ

Bảy kịch bản theo Tầng 3, Mục 13 của [đặc tả](../superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md), mỗi kịch bản một tệp. Mỗi tệp có: dữ liệu cần có trước, các bước bấm theo thứ tự, kết quả mong đợi ở từng bước, và việc cần làm nếu bước đó hỏng.

| # | Kịch bản | Thời lượng | Cần gì | Trạng thái |
|---|---|---|---|---|
| 1 | [Nhóm du lịch: 4 kiểu chia và gợi ý tối ưu](kich-ban-1-nhom-du-lich.md) | 4 phút | 1–2 điện thoại | Sẵn sàng |
| 2 | [Phòng trọ: chi tiêu định kỳ cần xác nhận số tiền](kich-ban-2-chi-tieu-dinh-ky.md) | 3 phút | 1 điện thoại | ⚠️ Chờ G3-5 merge vào `main` |
| 3 | [Thanh toán QR bằng tiền thật: đủ tiền và chuyển thiếu](kich-ban-3-thanh-toan-qr.md) | 4 phút | 2 điện thoại Android thật, tài khoản ngân hàng thật | Sẵn sàng sau khi làm phần chuẩn bị |
| 4 | [Phòng vệ webhook: sai chữ ký, gửi lặp, đổi giờ](kich-ban-4-phong-ve-webhook.md) | 3 phút | Laptop | Sẵn sàng |
| 5 | [Khoản chi đã khóa và khoản chi bù](kich-ban-5-khoan-chi-da-khoa.md) | 3 phút | 1 điện thoại, Swagger | Sẵn sàng |
| 6 | [Thanh toán trong hệ thống và chặn trả vượt nợ](kich-ban-6-thanh-toan-trong-he-thong.md) | 3 phút | 2 điện thoại Android thật, Swagger | Sẵn sàng sau khi làm phần chuẩn bị |
| 7 | [Chế độ máy bay: tạo khoản chi rồi tự đồng bộ](kich-ban-7-ngoai-tuyen.md) | 3 phút | 2 điện thoại | Sẵn sàng |

Kết quả các lần chạy thử ghi ở [ket-qua-chay-thu.md](ket-qua-chay-thu.md).

## Dựng dữ liệu

```bash
cd backend
npm run seed
```

Lệnh này dựng 6 tài khoản demo và 8 nhóm (kịch bản 3 có hai nhóm "Thanh toán QR — đủ tiền" và "Thanh toán QR — chuyển thiếu"). **Chạy lại trước mỗi lần diễn**: mỗi lần chạy, seed xóa các nhóm demo cũ rồi dựng lại từ đầu, nên những gì đã bấm ở lần diễn trước không còn. Seed chỉ đụng các nhóm do tài khoản demo (`@demo.test`) tạo, không xóa dữ liệu thật. Vì vậy **đừng dùng tài khoản demo để tạo nhóm thật**.

Seed dùng đúng cấu hình DB trong `backend/.env`. Muốn dựng lên DB đã deploy thì chạy với `DATABASE_URL` của DB đó.

## Tài khoản

Mật khẩu chung: **`Demo@2026`**. Đăng nhập bằng ô "Số điện thoại hoặc Email" trên màn hình đăng nhập.

| Tài khoản | Tên hiển thị | Dùng trong kịch bản |
|---|---|---|
| `an@demo.test` | Nguyễn Văn An | 1, 3, 5, 6, 7 |
| `binh@demo.test` | Trần Thị Bình | 1, 3, 6, 7 (người nhận tiền thật) |
| `chi@demo.test` | Lê Minh Chi | 1, 2, 5, 6, 7 |
| `dung@demo.test` | Phạm Quốc Dũng | 1, 2 |
| `ha@demo.test` | Đỗ Thu Hà | 2, 4 |
| `khoa@demo.test` | Vũ Đăng Khoa | 4 |

## Hai điện thoại

- **Máy 1** đăng nhập **An**: người trả tiền ở kịch bản 3 và 6, người thao tác chính ở kịch bản 1, 5, 7.
- **Máy 2** đăng nhập **Bình**: người nhận tiền ở kịch bản 3 và 6. Máy 2 phải là **Android thật**, cài app ngân hàng của chính tài khoản nhận tiền, và đã bật "Tự động ghi nhận thanh toán".

## Chuẩn bị một lần cho kịch bản 3 và 6 (làm trước ít nhất một ngày)

Hai kịch bản này chuyển tiền thật vào tài khoản ngân hàng của người cầm máy 2.

1. **Tài khoản nhận tiền của Bình.** Trên máy 2: Hồ sơ → **Tài khoản nhận tiền** → nhập ngân hàng, số tài khoản, tên chủ tài khoản thật. Hoặc đặt ba biến `DEMO_PAYEE_BANK_CODE`, `DEMO_PAYEE_ACCOUNT_NO`, `DEMO_PAYEE_ACCOUNT_NAME` rồi chạy `npm run seed`. Seed không bao giờ xóa tài khoản nhận tiền đã nhập trên app. Thiếu bước này thì bấm Thanh toán sẽ báo "Người nhận chưa thiết lập tài khoản nhận tiền".
2. **Bật cổng lắng nghe trên máy 2.** Hồ sơ → **Tự động ghi nhận thanh toán** → **Bật tính năng** → cấp quyền đọc thông báo trong cài đặt → quay lại bấm **Tôi đã bật xong**.
3. **Quy tắc đọc thông báo cho app ngân hàng thật.** Hiện chưa có quy tắc nào cho ngân hàng thật, mọi mẫu trong mã nguồn đều là giả định.
   1. Chuyển thử 1.000đ vào tài khoản của Bình, để máy 2 hứng được văn bản thông báo thật.
   2. Đăng nhập một tài khoản có email nằm trong `ADMIN_EMAILS` → Hồ sơ → **Quản trị** → **Cấu hình ngân hàng** → **Thêm ngân hàng**.
   3. Bấm **Dán từ mẫu đã hứng**, viết biểu thức "Mẫu tiền vào", bấm **Thử ngay**: phải ra đúng số tiền. Bấm Lưu.
4. **Diễn tập một lượt** kịch bản 3a với 1.000đ, xác nhận thanh toán tự hoàn tất.

## Trước khi lên (5 phút)

- [ ] Đã chạy `npm run seed` trên đúng backend sẽ dùng để diễn
- [ ] Máy 1 đã đăng nhập An, máy 2 đã đăng nhập Bình, cả hai đã mở qua từng nhóm demo khi có mạng (để app tải sẵn dữ liệu)
- [ ] Máy 2: thông báo của app ngân hàng đang bật, "Tự động ghi nhận thanh toán" đang bật
- [ ] Máy 1: app ngân hàng để chuyển tiền đã đăng nhập sẵn
- [ ] Laptop: backend chạy được, Swagger mở sẵn ở `/api/v1/docs` (kịch bản 5, 6), terminal mở sẵn ở thư mục `backend` (kịch bản 4)
- [ ] Video dự phòng cho kịch bản 3, 4, 7 mở được khi không có mạng

## Tránh khi diễn

Ba chỗ trên app hiện chưa nối dữ liệu thật. Kiểm tra trên máy ảo ngày 03/11/2026: bấm hoặc chỉ vào là lộ ngay trước lớp. Nên báo người phụ trách sửa trước buổi bảo vệ.

| Chỗ | Hiện tượng | Đi đường nào thay |
|---|---|---|
| **Trang chủ**: tên ở đầu trang và thẻ "Tổng số dư của bạn" | Luôn hiện "Nguyễn T.Hoài", +800.000đ / +1.250.000đ / −450.000đ và "Đã đồng bộ", bất kể ai đăng nhập hay đang ngoại tuyến (viết cứng trong `mobile/lib/features/home/presentation/home_screen.dart`) | Sau khi đăng nhập, vào thẳng tab **Groups** |
| Nút to **Giải quyết nợ** trong màn nhóm | Chỉ hiện "Tính năng đang được phát triển" | Tab **Số dư** → cuộn xuống → **Kế hoạch thanh toán** |
| Dòng tóm tắt của Kế hoạch thanh toán khi ngoại tuyến | Ghi "cần 0 giao dịch" vì gợi ý lấy từ máy chủ | Chỉ vào dòng đỏ "Cần có mạng để thực hiện" |

## Nguyên tắc khi một bước hỏng

Mỗi kịch bản có mục "Nếu hỏng". Nguyên tắc chung: **nói rõ đây là đường lui đã thiết kế sẵn**, rồi đi tiếp bằng đường lui đó. Đừng thử lại quá một lần trước lớp. Ví dụ: thông báo ngân hàng không về thì bấm **Tôi đã chuyển khoản** và để người nhận xác nhận tay. Đường thủ công này là thiết kế có chủ đích (đặc tả Mục 7.5), không phải chữa cháy.
