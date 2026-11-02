# Kịch bản 3: Thanh toán QR bằng tiền thật, đủ tiền và chuyển thiếu

**Chứng minh:** An quét VietQR bằng app ngân hàng thật và chuyển 2.000đ. Thông báo ngân hàng hiện trên máy của Bình, vài giây sau thanh toán **tự chuyển hoàn tất** và số dư cập nhật, **không ai gõ gì**. Lần thứ hai chuyển **thiếu**: hệ thống ghi đúng số thực nhận, không ghi theo số đã yêu cầu.

**Cần:** máy 1 (An) có app ngân hàng để chuyển; máy 2 (Bình) là Android thật, đã làm đủ [phần chuẩn bị cho kịch bản 3 và 6](README.md#chuẩn-bị-một-lần-cho-kịch-bản-3-và-6-làm-trước-ít-nhất-một-ngày). Tổng tiền thật chuyển đi là 3.000đ, vào tài khoản của người cầm máy 2.

**Nhóm:** `Thanh toán QR — đủ tiền` và `Thanh toán QR — chuyển thiếu`. Mỗi nhóm có An và Bình; Bình trả 4.000 chia đều nên **An nợ Bình 2.000**.

## 3a: Chuyển đủ tiền

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 (An) | Nhóm `Thanh toán QR — đủ tiền` → tab Số dư → **Kế hoạch thanh toán** → thẻ An → Bình 2.000 → **Thanh toán** | Màn "Thanh toán trong hệ thống": mã QR, "Chuyển cho Trần Thị Bình", "Mã: BTL……", đếm ngược "Hết hạn sau …" | "Mã tham chiếu BTL… nằm sẵn trong nội dung chuyển khoản của QR." |
| 2 | Máy 1 | Chụp màn hình QR → mở app ngân hàng → quét QR từ ảnh → xác nhận chuyển 2.000 | App ngân hàng điền sẵn số tài khoản, số tiền, nội dung có mã BTL… | |
| 3 | Máy 2 (Bình) | Không chạm gì, để màn hình sáng | Thông báo "+2,000" của app ngân hàng hiện lên | "Máy của Bình đọc thông báo này, ký rồi gửi lên máy chủ." |
| 4 | Máy 1 | Không chạm gì | Trong vài giây, màn QR chuyển sang **Hoàn tất** (app tự kiểm tra 3 giây một lần) | "Không ai bấm xác nhận." |
| 5 | Máy 1 | Quay lại tab Số dư | An về 0, nhóm đã cân bằng | |

## 3b: Chuyển thiếu

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 6 | Máy 1 | Nhóm `Thanh toán QR — chuyển thiếu` → Kế hoạch thanh toán → **Thanh toán** 2.000 | Màn QR 2.000 | |
| 7 | Máy 1 | Trong app ngân hàng, **sửa số tiền thành 1.000** rồi chuyển. Nếu app khóa số tiền của QR: chuyển tay tới số tài khoản của Bình, nội dung ghi đúng mã BTL… trên màn QR | Máy 2 nhận thông báo "+1,000" | "Người trả chuyển thiếu, chuyện có thật ngoài đời." |
| 8 | Máy 1 | Chờ màn QR hoàn tất → mở chi tiết thanh toán | **Thực nhận 1.000**, số tiền đề xuất vẫn 2.000 | "Số đã yêu cầu không bao giờ bị sửa; số thực nhận ghi riêng, đúng như ngân hàng báo." |
| 9 | Máy 1 | Tab Số dư | **An vẫn còn nợ Bình 1.000** | "Số dư tính theo tiền thực nhận, không theo số yêu cầu." |

## Nếu hỏng

- **Thông báo không về sau khoảng 30 giây** (sóng yếu, máy 2 tắt màn hình, quy tắc đọc sai): trên máy 1 bấm **Tôi đã chuyển khoản**, sau đó trên máy 2 vào thanh toán bấm **Xác nhận đã nhận**. Nói: "Đây là đường lui thủ công đã thiết kế sẵn, thanh toán không bao giờ phụ thuộc hoàn toàn vào việc đọc được thông báo."
- **"Người nhận chưa thiết lập tài khoản nhận tiền"** khi bấm Thanh toán: chưa làm bước 1 của phần chuẩn bị. Vào Hồ sơ của Bình → Tài khoản nhận tiền.
- **"Mã đã hết hạn"**: bấm **Tạo mã mới**. Nếu đã lỡ chuyển bằng mã cũ thì *không* tạo mã mới mà dùng đường thủ công.
- **Mọi thứ đều hỏng**: chiếu video quay sẵn của kịch bản 3.

## Đã kiểm trước

- Ngày 03/11/2026, chạy qua API: đường lui "Tôi đã chuyển khoản" → "Xác nhận đã nhận" hoàn tất đúng. Khi Bình chưa có tài khoản nhận tiền, tạo QR bị chặn với lỗi `PAYEE_PAYOUT_ACCOUNT_MISSING`.
- **Chưa chạy với tiền thật**, vì cần máy Android thật và quy tắc ngân hàng thật. Ghi kết quả vào [ket-qua-chay-thu.md](ket-qua-chay-thu.md).
