# Kịch bản 2: Phòng trọ, chi tiêu định kỳ cần xác nhận số tiền

> ⚠️ **Chưa chạy được.** Tính năng chi tiêu định kỳ (gói G3-5) đang nằm trên nhánh `G3-5`, chưa merge vào `main`. Các bước dưới đây viết theo đặc tả Mục 7.6. Khi G3-5 merge cần làm 3 việc:
> 1. Sửa tên nút cho khớp giao diện thật.
> 2. Thêm quy tắc "Tiền điện" vào `scenario2()` trong `backend/src/database/seeds/demo.seed.ts`.
> 3. Chạy thử và ghi vào [ket-qua-chay-thu.md](ket-qua-chay-thu.md).

**Chứng minh:** với dịch vụ có số tiền đổi theo tháng (tiền điện), quy tắc định kỳ ở chế độ **cần xác nhận** không tự sinh khoản chi. Đến hạn, hệ thống nhắc người phụ trách nhập số tiền thực; xác nhận xong mới sinh khoản chi và tính công nợ. Ngược lại, tiền nhà là số cố định nên dùng chế độ **tự động**.

**Nhóm:** `Phòng trọ 302`, gồm Chi (trưởng nhóm), Dũng, Hà.

## Dữ liệu có sẵn sau `npm run seed`

| Khoản chi | Số tiền | Người trả | Kiểu chia |
|---|---:|---|---|
| Tiền nhà tháng 10 | 4.500.000 | Chi | Chia đều 3 người |
| Tiền điện tháng 9 | 612.000 | Dũng | Chia đều 3 người |

**Còn thiếu, chờ G3-5:** quy tắc định kỳ "Tiền điện", chế độ cần xác nhận, người phụ trách Dũng, đến hạn ngay hôm diễn. Thêm quy tắc "Tiền nhà" chế độ tự động để so sánh.

## Các bước (bản nháp theo đặc tả)

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 đăng nhập **Chi** | Mở nhóm, xem 2 khoản chi có sẵn | Tiền điện tháng 9 là 612.000 | "Tiền điện mỗi tháng một khác, không thể đặt sẵn số tiền." |
| 2 | Máy 1 | Mở danh sách quy tắc định kỳ | "Tiền nhà" (tự động, 4.500.000) và "Tiền điện" (cần xác nhận, không có số tiền cố định) | Phân biệt hai chế độ |
| 3 | Máy 1 đổi sang **Dũng** | Mở lời nhắc "Tiền điện đến hạn", nhập **587.000**, xác nhận | Sinh khoản chi "Tiền điện tháng 10" 587.000, chia đều 3 người | "Chỉ khi người phụ trách xác nhận số thật mới phát sinh công nợ." |
| 4 | Máy 1 | Tab Số dư | Số dư cập nhật theo 587.000 | |

## Nếu hỏng

- Chưa merge kịp G3-5: bỏ qua kịch bản này. Trình bày bằng slide và đặc tả Mục 7.6, nói rõ đây là phần đang hoàn thiện.
