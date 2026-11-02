# Kịch bản 1: Nhóm du lịch, 4 kiểu chia và gợi ý tối ưu

**Chứng minh:** một nhóm 4 người với 6 khoản chi dùng đủ 4 kiểu chia, số dư tính đúng tới từng đồng, và hệ thống gợi ý **3 lượt chuyển** thay cho 16 lượt nếu trả theo từng khoản. Khi thanh toán hoàn tất, mọi khoản chi tự khóa.

**Nhóm:** `Đà Lạt 4 ngày`, gồm An (trưởng nhóm), Bình, Chi, Dũng.

## Dữ liệu có sẵn sau `npm run seed`

| Khoản chi | Số tiền | Người trả | Kiểu chia trên app | Phần mỗi người |
|---|---:|---|---|---|
| Vé xe giường nằm Hà Nội – Đà Lạt | 1.600.000 | An | Chia đều (4 người) | 400.000 mỗi người |
| Homestay 3 đêm | 2.400.000 | Bình | Phần trăm 30/30/20/20 | An 720.000 · Bình 720.000 · Chi 480.000 · Dũng 480.000 |
| Lẩu gà lá é | 960.000 | Chi | Tùy chỉnh | An 300.000 · Bình 260.000 · Chi 200.000 · Dũng 200.000 |
| Thuê xe máy 2 ngày | 600.000 | Dũng | Chia đều (3 người, không có Chi) | 200.000 mỗi người |
| Vé tham quan Langbiang | 450.000 | An | Theo suất | An 150.000 · Bình 150.000 · Chi 150.000 · Dũng không đi |
| Cà phê và bánh tráng nướng | 340.000 | Bình | Chia đều (4 người) | 85.000 mỗi người |

Khoản "Theo suất": Bình và Chi mỗi người một suất 150.000, An ghi suất của mình 100.000. Phần dư 50.000 tự cộng về người trả (An), nên An vẫn chịu đủ 150.000.

**Số dư:** An **+195.000** · Bình **+925.000** · Chi **−355.000** · Dũng **−765.000** (tổng bằng 0).

**Gợi ý tối ưu:** Dũng → Bình 765.000 · Chi → Bình 160.000 · Chi → An 195.000.

## Các bước

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 (An) | Mở nhóm `Đà Lạt 4 ngày`, tab **Khoản chi (6)** | 6 khoản chi như bảng trên | "Một chuyến đi 4 người, 6 khoản chi, đủ 4 kiểu chia." |
| 2 | Máy 1 | Chạm "Homestay 3 đêm", rồi "Vé tham quan Langbiang" | Phần trăm 30/30/20/20; Theo suất 150.000 mỗi người, Dũng không có tên | Giải thích vì sao có 4 kiểu chia: phòng đôi và phòng ghép, người không đi |
| 3 | Máy 1 | Tab **Số dư** | An +195.000, Bình +925.000, Chi −355.000, Dũng −765.000 | "Số dương là nhóm đang nợ mình. Tổng luôn bằng 0." |
| 4 | Máy 1 | Cuộn xuống cuối tab Số dư → **Kế hoạch thanh toán** (đừng bấm nút "Giải quyết nợ" ở trên, xem [README](README.md#tránh-khi-diễn)) | "Cần thực hiện **3 chuyển khoản** · Tổng tiền chuyển **1120k**", mục "Gợi ý của hệ thống" có đúng 3 thẻ như trên | "Trả theo từng khoản là 16 lượt chuyển, hệ thống rút còn 3." Bấm biểu tượng thông tin để mở "Về thuật toán gợi ý". |
| 5 | Máy 1 đổi sang **Dũng** | Hồ sơ → Đăng xuất → đăng nhập `dung@demo.test`. Vào nhóm → Kế hoạch thanh toán → thẻ Dũng → Bình 765.000 → **Tôi đã chuyển** | Thẻ chuyển sang mục chờ xác nhận | "Dũng chuyển khoản ngoài app rồi báo trong app." |
| 6 | Máy 2 (Bình) | Mở nhóm, tab Số dư | Dải "Có 1 thanh toán chờ bạn xác nhận" | |
| 7 | Máy 2 | Mở thanh toán → **Xác nhận đã nhận** | Thanh toán hoàn tất | "Phải đúng người nhận xác nhận, người trả không tự hoàn tất được." |
| 8 | Máy 1 hoặc 2 | Tab Khoản chi, rồi tab Số dư | **Cả 6 khoản chi chuyển trạng thái khóa**; Dũng về 0, Bình còn +160.000 | "Đã có tiền đi theo số dư này, nên các khoản chi bị khóa: không ai sửa được số tiền nữa (xem kịch bản 5)." |

## Nếu hỏng

- **"Không tải được gợi ý"**: kéo xuống để tải lại. Vẫn lỗi thì dùng bảng số dư ở bước 3 và giải thích bằng lời: người nợ nhiều nhất trả người được nợ nhiều nhất, lặp lại cho tới khi hết.
- **Không có máy 2**: làm bước 6–7 trên máy 1, bằng cách đăng xuất Dũng rồi đăng nhập `binh@demo.test`.
- **Bấm nhầm, số liệu lệch**: chạy lại `npm run seed` và tải lại nhóm (mất khoảng 10 giây).

## Đã kiểm trước

Ngày 03/11/2026, chạy qua API trên DB vừa seed: đúng 3 gợi ý (765.000 / 160.000 / 195.000). Sau khi Dũng chuyển và Bình xác nhận, cả 6 khoản chi chuyển `LOCKED`, Dũng về 0, Bình còn +160.000.
