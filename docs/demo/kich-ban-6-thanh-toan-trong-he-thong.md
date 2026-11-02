# Kịch bản 6: Thanh toán trong hệ thống và chặn trả vượt nợ

**Chứng minh:** một người đang nợ bấm "Thanh toán trong hệ thống", quét QR và trả. Thông báo ngân hàng về thì **số dư về đúng 0**. Khi đã hết nợ mà cố trả tiếp thì **bị từ chối kèm giải thích** (QT-17). Kịch bản chạy qua QĐ-3, khóa theo từng trường, trần số tiền thanh toán và công thức số dư ở Mục 6.1.

**Đối chiếu với đặc tả:** đặc tả viết "A trả 90.000, B bấm Thanh toán". Trong dữ liệu demo, **A là Bình** (người nhận tiền thật, cầm máy 2) và **B là An** (máy 1).

**Cần:** giống kịch bản 3, gồm máy 2 Android thật đã bật lắng nghe và tài khoản nhận tiền thật của Bình. Tiền thật chuyển đi là 30.000đ vào tài khoản của người cầm máy 2.

**Nhóm:** `Ăn trưa 3 người`, gồm Bình, An, Chi. Bình trả "Cơm tấm trưa thứ Sáu" 90.000, chia đều 3 người.

**Số dư ban đầu:** Bình +60.000 · An −30.000 · Chi −30.000.

## Các bước

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 (An) | Nhóm `Ăn trưa 3 người` → tab Số dư | An −30.000 | |
| 2 | Máy 1 | **Kế hoạch thanh toán** → thẻ An → Bình 30.000 → **Thanh toán** | Màn "Thanh toán trong hệ thống" với QR 30.000 và mã BTL… | "Số tiền lấy từ số dư thực ngay lúc bấm, không lấy bản tải từ trước." |
| 3 | Máy 1 | Quét QR bằng app ngân hàng (chụp màn hình rồi quét từ ảnh) → chuyển 30.000 | Máy 2 nhận thông báo "+30,000" | |
| 4 | Máy 1 | Không chạm gì | Màn QR chuyển **Hoàn tất**; tab Số dư: **An = 0**, Bình +30.000, Chi −30.000 | "Số dư của An về đúng 0." |
| 5 | Máy 1 | Mở lại Kế hoạch thanh toán | **Không còn thẻ nào cho An**, chỉ còn Chi → Bình 30.000 | "Giao diện không cho An trả tiếp." |
| 6 | Swagger | `POST /auth/demo` với `an@demo.test` / `Demo@2026` → **Authorize**. `GET /groups/{id}` lấy `id` thành viên của Bình. `POST /groups/{id}/settlements/pay` với `{"toMemberId":"<id của Bình>","amount":"30000"}` | **400 `AMOUNT_EXCEEDS_LIMIT`**: "Người trả đang không nợ nhóm khoản nào đối với người nhận này. Nếu có chi phí phát sinh, hãy tạo khoản chi mới." | "Gọi thẳng API vẫn bị chặn. Máy chủ kiểm trần số tiền ngay lúc tạo, theo số dư thực." |

## Nếu hỏng

- **Thông báo không về**: trên máy 1 bấm **Tôi đã chuyển khoản**, trên máy 2 bấm **Xác nhận đã nhận**. Kết quả các bước 4–6 giữ nguyên. Nói rõ đây là đường lui thủ công đã thiết kế sẵn.
- **"Người nhận chưa thiết lập tài khoản nhận tiền"**: xem phần chuẩn bị trong [README](README.md).
- **Bước 6 trả 401**: token hết hạn (15 phút), gọi lại `POST /auth/demo`.

## Đã kiểm trước

Ngày 03/11/2026, chạy qua API bằng đường thủ công thay cho thông báo ngân hàng thật:
- An mở thanh toán 30.000, thanh toán hoàn tất, An về 0.
- Trả tiếp bị chặn đúng `400 AMOUNT_EXCEEDS_LIMIT` kèm thông báo ở trên.
- **Chưa chạy với tiền thật.** Ghi kết quả vào [ket-qua-chay-thu.md](ket-qua-chay-thu.md).
