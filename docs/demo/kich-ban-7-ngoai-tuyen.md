# Kịch bản 7: Chế độ máy bay, tạo khoản chi rồi tự đồng bộ

**Chứng minh:** đây là điểm nhấn kỹ thuật phía mobile (đặc tả Mục 7.14):
- Đang ở chế độ máy bay vẫn tạo được khoản chi. Khoản chi hiện ngay với dấu "chờ đồng bộ", và số dư ghi rõ là số tạm tính.
- Tắt chế độ máy bay, hai khoản chi **tự đồng bộ** lên máy chủ mà không ai bấm gì, và máy khác thấy được.

Đây là kịch bản gây ấn tượng nhất, cũng là kịch bản dễ hỏng nhất vì phụ thuộc mạng của phòng học. **Phải chạy thử 3 lần ở 3 điều kiện mạng** (Wi-Fi, 4G, hotspot) và có video dự phòng.

**Nhóm:** `Đi chợ cuối tuần`, gồm An, Bình, Chi. Có sẵn "Rau củ chợ sáng" 150.000 (An trả) và "Thịt và cá" 330.000 (Bình trả), cả hai chia đều 3 người.

**Số dư ban đầu:** An −10.000 · Bình +170.000 · Chi −160.000.

## Chuẩn bị

Máy 1 (An) mở nhóm `Đi chợ cuối tuần` **khi đang có mạng** ít nhất một lần, để app tải dữ liệu về máy.

## Các bước

| # | Máy | Thao tác | Kết quả mong đợi | Nói |
|---|---|---|---|---|
| 1 | Máy 1 (An) | Kéo thanh thông báo → bật **chế độ máy bay** | Trên cùng hiện dải "Ngoại tuyến · dữ liệu cập nhật lúc …", dưới tổng chi hiện **Số liệu tạm tính, chưa đồng bộ**; nhóm và khoản chi vẫn xem được | "Quán ăn, chợ, điểm du lịch thường mất sóng, đúng lúc cần ghi chi tiêu nhất." |
| 2 | Máy 1 | **Thêm chi**: "Trái cây" 90.000, An trả, Chia đều 3 người → **Lưu khoản chi** | Màn đóng ngay, thông báo "Đã lưu, sẽ đồng bộ khi có mạng"; khoản chi hiện với nhãn **Chờ đồng bộ**; thẻ tổng chuyển "Bạn được nhận 50k" | Chỉ ra: ô ảnh hóa đơn báo "Cần mạng để đính kèm ảnh", đúng giới hạn đã nêu trong đặc tả |
| 3 | Máy 1 | Thêm khoản chi thứ hai: "Gia vị" 45.000, An trả, Chia đều 3 người | Cũng hiện **Chờ đồng bộ**; tổng chi 615k, "Bạn được nhận 80k" | |
| 4 | Máy 1 | Tab **Số dư** | Bình 125k · An 80k · Chi −205k, kèm nhãn tạm tính | "Số dư lúc ngoại tuyến là số tạm tính tại máy, giao diện nói rõ điều đó." |
| 5 | Máy 1 | Cuộn xuống → **Kế hoạch thanh toán** | Dòng đỏ **"Cần có mạng để thực hiện"**, không có nút thanh toán nào. Dòng tóm tắt ghi "0 giao dịch" vì gợi ý lấy từ máy chủ: đừng chỉ vào dòng này | "Cố ý không cho tạo thanh toán khi ngoại tuyến: thanh toán phụ thuộc số dư của cả nhóm tại thời điểm thực." |
| 6 | Máy 2 (Bình) | Mở nhóm `Đi chợ cuối tuần` | **Chưa** thấy 2 khoản mới | "Máy chủ chưa biết gì." |
| 7 | Máy 1 | Quay về tab Khoản chi → **tắt chế độ máy bay**, không bấm gì thêm | **Sau khoảng 20–25 giây** (đo trên máy ảo), dải "Ngoại tuyến", nhãn "Chờ đồng bộ" và nhãn tạm tính đều biến mất | Trong lúc chờ, nói: "Hàng đợi tự gửi khi mạng có lại, đúng thứ tự tạo, không cần ai bấm." Đừng im lặng nhìn màn hình |
| 8 | Máy 2 | Kéo xuống để tải lại, hoặc chờ tối đa 30 giây | Thấy "Trái cây" và "Gia vị". Số dư **An +80.000 · Bình +125.000 · Chi −205.000** khớp máy 1 | "Máy khác thấy ngay; khoản chi không bị nhân đôi dù có gửi lại." |

## Tình huống phụ (nếu còn thời gian)

Ở bước 3, **vuốt tắt hẳn app** rồi mở lại trước khi tắt chế độ máy bay. Hai khoản chi vẫn nằm trong hàng đợi và đồng bộ **đúng một lần**. Mỗi thao tác mang một khóa chống trùng (`Idempotency-Key`), nên máy chủ không ghi hai lần.

Lưu ý: app mở lại sẽ vào **trang chủ**. Thẻ tổng số dư ở trang chủ hiện là số viết cứng (xem [README](README.md#tránh-khi-diễn)), nên vào thẳng tab Groups.

## Nếu hỏng

- **Đã tắt chế độ máy bay mà không tự đồng bộ**: mạng phòng học chưa thông. Chờ biểu tượng Wi-Fi/4G hiện hẳn, đưa app ra nền rồi mở lại (app đồng bộ khi quay lại foreground), hoặc kéo xuống để tải lại.
- **Wi-Fi phòng học chặn**: chuyển sang 4G hoặc hotspot của máy khác. Đây là lý do phải chạy thử ở 3 điều kiện mạng.
- **Khoản chi rơi vào trạng thái lỗi** (máy chủ từ chối): mở khoản chi để xem lời khuyên (Gửi lại / Sửa và gửi lại / Bỏ). Đây cũng là một tính năng nên có thể trình bày.
- **Mọi thứ đều hỏng**: chiếu video quay sẵn của kịch bản 7.

## Đã kiểm trước

Ngày 03/11/2026:
- **Phía máy chủ**: gửi hai lần cùng một `Idempotency-Key` chỉ sinh **một** khoản chi; máy khác gọi `/groups/{id}/changes` thấy khoản chi mới.
- **Trên máy ảo Pixel 7 (Android 16), chạy đủ bước 1–8 và cả tình huống phụ**: máy chủ nhận cả 2 khoản sau khoảng 23 giây; số dư trên máy chủ khớp đúng An +80.000 · Bình +125.000 · Chi −205.000; tắt hẳn app rồi mở lại vẫn đồng bộ đúng một lần. Chi tiết ở [ket-qua-chay-thu.md](ket-qua-chay-thu.md).
- **Chưa chạy 3 lần trên máy thật ở 3 điều kiện mạng.**
