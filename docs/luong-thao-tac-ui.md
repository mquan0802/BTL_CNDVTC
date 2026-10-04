# Luồng thao tác người dùng – 4 màn hình chính

Tài liệu mô tả luồng thao tác trên 4 màn hình: **Trang chủ**, **Nhóm của tôi**, **Bạn bè (Tổng kết nợ)** và **Chi tiết nhóm – tab Số dư**.

## Thành phần dùng chung

- **Bottom navigation** gồm 4 tab: `Home` · `Groups` · `Activity` · `Profile`. Tab đang chọn được tô xanh.
- **Nút FAB (+)** ở góc dưới bên phải, có ở các màn Trang chủ, Nhóm của tôi, Bạn bè → mở form **Thêm chi tiêu**. Màn Chi tiết nhóm không có FAB (dùng nút `+ Thêm chi` trên thanh thao tác). Ở màn có nhóm, form tự điền sẵn nhóm đó.
- **Số tiền hiển thị gọn**: ở những chỗ chật (thẻ, dòng khoản chi), số từ 1.000 đ trở lên đổi sang nghìn (`6000k`, `350k`), dưới 1.000 đ giữ nguyên. Ở thẻ tổng và form, số đầy đủ có dấu chấm (`12.043.000 đ`).
- Số tiền dương (màu xanh) = **bạn cần nhận**; số âm (màu đỏ) = **bạn đang nợ**; `0đ` = **đã cân bằng**.

---

## 1. Trang chủ (Home)

**Vào từ:** mở app sau khi đăng nhập, hoặc bấm tab `Home`.

### Bố cục

1. **Header**: avatar + lời chào "Xin chào, *Tên người dùng*", nút chuông thông báo.
2. **Segment** `Trang chủ` | `Nhóm của tôi`.
3. **Thẻ tổng số dư**: tổng số dư (vd. `+800,000đ`), nhãn `Đã đồng bộ`, chia 2 cột `Cần nhận` / `Bạn nợ`.
4. **Thao tác nhanh**: `Thêm chi tiêu` · `Tạo nhóm` · `Thanh toán`.
5. **Nhóm của bạn**: danh sách rút gọn các nhóm (tên, nhãn loại, vai trò, số thành viên, số dư) + link `Xem tất cả`.

### Lý do thiết kế

- **Thẻ tổng số dư đặt ở đầu màn** để người dùng nhìn một cái là biết mình đang được nợ bao nhiêu (`Cần nhận`), đang nợ bao nhiêu (`Bạn nợ`), và số dư ròng (`+800.000đ`). Đây là câu hỏi đầu tiên người dùng muốn trả lời khi mở app, nên không để nó nằm dưới danh sách.
- **Hai cột `Cần nhận` / `Bạn nợ` tách riêng** thay vì chỉ hiện số ròng: số ròng có thể bằng 0 trong khi vẫn còn nhiều khoản nợ hai chiều. Tách hai cột để không che mất thông tin đó.
- **Nhãn `Đã đồng bộ`** trấn an người dùng rằng số liệu là mới nhất, vì đây là con số họ dựa vào để quyết định có cần thanh toán hay không.
- **Thao tác nhanh ngay dưới thẻ tổng** (`Thêm chi tiêu`, `Tạo nhóm`, `Thanh toán`) để ba việc thường gặp nhất chỉ cách một chạm, không phải đi qua menu.
- **Danh sách nhóm rút gọn** cho thấy mỗi nhóm đang ở trạng thái nào (vai trò, số dư) ngay trên trang chủ, để người dùng nhảy thẳng vào nhóm cần xử lý mà không phải mở tab `Nhóm` trước.

### Luồng thao tác

| Người dùng làm | Kết quả |
|---|---|
| Bấm avatar | Mở **Profile** |
| Bấm chuông | Mở danh sách thông báo (nhắc nợ, khoản chi mới, thanh toán) |
| Bấm segment `Nhóm của tôi` | Chuyển sang màn **Nhóm của tôi** (màn 2) |
| Bấm `Cần nhận` / `Bạn nợ` | Mở màn **Bạn bè** (màn 3), lọc theo người cần nhận / người mình nợ |
| Bấm `Thêm chi tiêu` | Mở form thêm chi tiêu → chọn nhóm → nhập số tiền, người trả, cách chia → Lưu → quay lại, số dư cập nhật |
| Bấm `Tạo nhóm` | Mở form tạo nhóm → nhập tên, loại nhóm, mời thành viên → Lưu → vào **Chi tiết nhóm** vừa tạo |
| Bấm `Thanh toán` | Mở danh sách khoản đang nợ → chọn người → màn **Giải quyết nợ** (QR/STK ngân hàng) |
| Bấm một nhóm trong danh sách | Mở **Chi tiết nhóm** (màn 4) |
| Bấm `Xem tất cả` | Chuyển sang màn **Nhóm của tôi** (màn 2) |
| Kéo xuống | Làm mới dữ liệu, cập nhật trạng thái `Đã đồng bộ` |

### Sơ đồ luồng

```mermaid
flowchart TD
    H["Trang chủ"] --> A1["Bấm avatar"] --> P["Profile"]
    H --> A2["Bấm chuông"] --> N["Danh sách thông báo"]
    H --> A3["Segment Nhóm của tôi / Xem tất cả"] --> G["Màn 2: Nhóm của tôi"]
    H --> A4["Bấm Cần nhận / Bạn nợ"] --> F["Màn 3: Bạn bè - đã lọc"]
    H --> A5["Thêm chi tiêu / FAB +"] --> E1["Chọn nhóm"] --> E2["Nhập số tiền, người trả, cách chia"] --> E3{"Hợp lệ?"}
    E3 -- Không --> E2
    E3 -- Có --> E4["Lưu"] --> H
    H --> A6["Tạo nhóm"] --> C1["Nhập tên, loại, mời thành viên"] --> C2["Lưu"] --> D["Màn 4: Chi tiết nhóm"]
    H --> A7["Thanh toán"] --> S1["Chọn khoản đang nợ"] --> S["Giải quyết nợ - QR"]
    H --> A8["Bấm một nhóm"] --> D
    H --> A9["Kéo xuống"] --> R["Làm mới dữ liệu"] --> H
```

---

## 2. Nhóm của tôi (Groups – tab "Nhóm của tôi")

**Vào từ:** tab `Groups`, segment `Nhóm của tôi` ở Trang chủ, hoặc `Xem tất cả`.

### Bố cục

1. **Header**: tiêu đề "Nhóm của tôi", phụ đề "Bạn đang tham gia *N* nhóm chi tiêu", nút `+ Tạo nhóm`.
2. **Segment** `Nhóm của tôi (4)` | `Bạn bè (8)`.
3. **Danh sách thẻ nhóm**, mỗi thẻ gồm: avatar chữ cái, tên nhóm, nhãn loại (Du lịch, Dã ngoại, Sinh hoạt…), vai trò (`Chủ nhóm`/`Thành viên`) · số khoản chi, số dư của bạn + trạng thái (`Bạn cần nhận` / `Bạn nợ` / `Đã cân bằng`), `Tổng chi`, link `Xem chi tiết >`.

### Lý do thiết kế

- **Mỗi thẻ hiện số dư của chính mình trong nhóm** (`+350k` Bạn cần nhận / `-120k` Bạn nợ / `0 đ` Đã cân bằng) thay vì chỉ tổng chi: người dùng cần biết nhóm này họ đang được nhận hay phải trả, không phải chỉ biết nhóm đã chi bao nhiêu. Số hiển thị gọn để cột số không chiếm hết chỗ tên nhóm. Nếu chưa tải được số dư (backend cũ) thì ẩn phần này, không hiện "Đã cân bằng" giả.
- **Màu xanh / đỏ / xám** ứng với cần nhận / đang nợ / đã cân bằng để so sánh nhanh nhiều nhóm mà không cần đọc từng con số.
- **Tách `Nhóm của tôi` và `Bạn bè` bằng segment** vì hai đối tượng khác nhau: một bên là chi tiêu theo nhóm, một bên là công nợ theo từng người. Gộp chung sẽ làm người dùng khó biết đang xem góc nhìn nào.
- **Nhãn loại (Du lịch, Sinh hoạt…) và vai trò** giúp phân biệt nhanh các nhóm có tên gần giống nhau, và biết mình có quyền sửa nhóm hay không.

### Luồng thao tác

| Người dùng làm | Kết quả |
|---|---|
| Bấm `+ Tạo nhóm` | Mở form tạo nhóm → Lưu → nhóm mới xuất hiện đầu danh sách, số đếm tăng |
| Bấm segment `Bạn bè` | Chuyển sang màn **Bạn bè** (màn 3) |
| Bấm vào thẻ nhóm hoặc `Xem chi tiết >` | Mở **Chi tiết nhóm** (màn 4) |
| Bấm FAB (+) | Thêm chi tiêu (phải chọn nhóm) |
| Kéo xuống | Làm mới danh sách nhóm |

### Sơ đồ luồng

```mermaid
flowchart TD
    G["Nhóm của tôi"] --> B1["Bấm + Tạo nhóm"] --> C1["Nhập tên, loại, mời thành viên"] --> C2{"Hợp lệ?"}
    C2 -- Không --> C1
    C2 -- Có --> C3["Lưu"] --> C4["Nhóm mới lên đầu danh sách, số đếm +1"] --> G
    G --> B2["Segment Bạn bè"] --> F["Màn 3: Bạn bè"]
    G --> B3["Bấm thẻ nhóm / Xem chi tiết"] --> D["Màn 4: Chi tiết nhóm"]
    G --> B4["FAB +"] --> E["Thêm chi tiêu - chọn nhóm"] --> G
    G --> B5["Kéo xuống"] --> R["Làm mới danh sách"] --> G
```

---

## 3. Bạn bè – Tổng kết nợ (Groups – tab "Bạn bè")

**Vào từ:** segment `Bạn bè` ở màn 2, hoặc bấm `Cần nhận`/`Bạn nợ` ở Trang chủ.

### Bố cục

1. **Thẻ tổng kết nợ bạn bè**: số người có giao dịch, `Bạn cần thu` (vd. `+1.700.000đ`), `Bạn đang nợ` (vd. `-450.000đ`), dòng "Tất cả công nợ đã đồng bộ tự động" + link `Chi tiết >`.
2. **Ô tìm kiếm** "Tìm bạn bè theo tên, số điện thoại…" + **nút lọc**.
3. **Danh sách thẻ bạn bè**, mỗi thẻ gồm: avatar chữ cái + chấm trạng thái online, tên, nhãn (`Đã xác thực` / `Cần trả`), số nhóm chung + tên nhóm, số tiền (`CẦN NHẬN` xanh / `BẠN NỢ` đỏ), và thanh hành động phía dưới.

### Thanh hành động theo trạng thái

- **Bạn cần nhận** → dòng "Tổng hợp từ *N* nhóm chung" + nút `🔔 Nhắc nợ` + nút `>`.
- **Bạn đang nợ** → hiển thị ngân hàng + STK của bạn đó (vd. `MB Bank: 0987654321`) + nút `Giải quyết nợ` + nút `>`.

### Lý do thiết kế

- **Tổng kết nợ đặt ở đầu** (`Bạn cần thu` / `Bạn đang nợ`) để có cái nhìn tổng thể trước khi đi vào từng người, giống thẻ tổng ở Trang chủ nhưng chỉ tính riêng công nợ bạn bè.
- **Công nợ được tổ chức theo từng người, không theo từng nhóm.** Trong thực tế người dùng trả tiền cho một người cụ thể, không trả "cho nhóm". Nên mỗi thẻ là một người, và số tiền là tổng hợp từ mọi nhóm chung, kèm dòng `Tổng hợp từ N nhóm chung` để người dùng biết con số đến từ đâu.
- **Nút hành động đổi theo chiều nợ**: người khác nợ mình thì hiện `Nhắc nợ` (việc của mình là đòi), mình nợ họ thì hiện `Giải quyết nợ` và STK (việc của mình là trả). Hai trường hợp này cần hai hành động khác nhau, nên không dùng chung một nút.
- **Hiện STK ngân hàng ngay trên thẻ** khi mình đang nợ, để người dùng chuyển khoản mà không cần mở thêm màn hình nào.
- **Ô tìm kiếm và nút lọc** vì danh sách bạn bè có thể dài; lọc theo `Cần nhận` / `Bạn nợ` giúp chỉ xem những người cần xử lý.

### Luồng thao tác

| Người dùng làm | Kết quả |
|---|---|
| Gõ vào ô tìm kiếm | Lọc danh sách theo tên / số điện thoại ngay khi gõ |
| Bấm nút lọc | Mở bộ lọc: Tất cả / Cần nhận / Bạn nợ / Đã cân bằng, sắp xếp theo số tiền |
| Bấm `Nhắc nợ` | Gửi thông báo nhắc nợ cho bạn đó → hiện toast "Đã gửi nhắc nợ" (giới hạn tần suất để tránh spam) |
| Bấm vào STK | Sao chép số tài khoản vào clipboard |
| Bấm `Giải quyết nợ` | Mở màn **Giải quyết nợ**: QR chuyển khoản + số tiền → người dùng chuyển khoản → bấm `Đã thanh toán` → khoản nợ chuyển sang chờ bạn kia xác nhận |
| Bấm thẻ bạn bè hoặc nút `>` | Mở **Chi tiết công nợ với bạn đó**: danh sách khoản chi theo từng nhóm chung |
| Bấm FAB (+) | Thêm chi tiêu |

### Sơ đồ luồng

```mermaid
flowchart TD
    F["Bạn bè - Tổng kết nợ"] --> T1["Gõ tìm kiếm"] --> L["Danh sách đã lọc"] --> F
    F --> T2["Bấm nút lọc"] --> T3["Chọn Tất cả / Cần nhận / Bạn nợ / Đã cân bằng"] --> L
    F --> T4["Bấm thẻ bạn bè / nút >"] --> CB["Chi tiết công nợ với bạn đó"]
    F --> K{"Trạng thái với bạn đó?"}
    K -- "Bạn cần nhận" --> N1["Bấm Nhắc nợ"] --> N2{"Đã nhắc gần đây?"}
    N2 -- Có --> N3["Báo: thử lại sau"]
    N2 -- Không --> N4["Gửi thông báo, toast Đã gửi nhắc nợ"]
    K -- "Bạn đang nợ" --> P0["Bấm STK"] --> P00["Sao chép STK"]
    K -- "Bạn đang nợ" --> P1["Bấm Giải quyết nợ"] --> P2["Màn QR + số tiền"] --> P3["Chuyển khoản qua app ngân hàng"] --> P4["Bấm Đã thanh toán"] --> P5["Chờ bạn kia xác nhận"] --> P6["Cập nhật số dư"] --> F
```

---

## 4. Chi tiết nhóm – tab Số dư

**Vào từ:** bấm một nhóm ở Trang chủ hoặc màn Nhóm của tôi.

### Bố cục

1. **Header**: nút back, tên nhóm (vd. `Thai Binh trip`), icon cấu hình nhóm.
2. **Hàng thành viên**: avatar chồng mí, `2 thành viên`, nhãn trạng thái nhóm (`Đang diễn ra` / `Đã lưu trữ`).
3. **Thẻ tổng chi tiêu nhóm**: tổng chi thật lấy từ API (vd. `12.043.000 đ`), đơn vị `VND`, `Gần nhất:` thời điểm khoản chi mới nhất, hiển thị theo `formatActivityTime`: `Hôm nay 14:20` / `Hôm qua 20:15` trong 2 ngày gần nhất, còn lại dạng `2 ngày trước` (ẩn nếu nhóm chưa có khoản chi). Và chip **số dư của bạn** trong nhóm, đổi sang nghìn: `Bạn phải trả 120k` (đang nợ nhóm), `Bạn được nhận 6011k` (nhóm đang nợ bạn), `Bạn đã cân bằng`. Chip ẩn khi chưa tải được số dư.
4. **Thanh thao tác 3 nút** (thẻ cao, icon phía trên, nhãn bên dưới, bằng nhau): `+ Thêm chi` (nền đậm) · `Giải quyết nợ` (nền nhạt, icon QR) · `Nhắc nợ` (nền trắng, icon chuông).
5. **Tab**: `Khoản chi (4)` · `Số dư` · `Thống kê` · `Nhật ký`.
6. **Tab Khoản chi** gồm:
   - Thanh **tìm kiếm** "Tìm theo mô tả…" và nút **lọc**; dòng `Tổng cộng (N)` kèm tổng tiền đang lọc.
   - Mỗi khoản chi: icon, tên, nhãn trạng thái (`Đang mở`), `Đã trả bởi …`, số người chia. Bên phải gồm:
     - **Tổng khoản chi** (không dấu, đổi sang nghìn, vd. `33k`, `2000k`), kèm icon **sửa** nếu chính bạn là người tạo.
     - **Phần ròng của bạn** (có dấu, đổi sang nghìn, kèm nhãn), vd. `+16k · Bạn cần nhận` (xanh) hoặc `-33k · Bạn nợ` (đỏ). Khoản chi không liên quan đến bạn thì không hiện dòng này.
     - Dòng mô tả có thể xuống 2–3 dòng khi tên người trả hoặc thời gian dài (vd. `Đã trả bởi dtu0707 · 2 ngày trước`); chiều cao dòng tự co theo nội dung.
7. **Tab Số dư** gồm:
   - **Số dư từng thành viên** (*N* người): avatar, tên (dòng của mình ghi "Bạn"), trạng thái `Cần nhận`/`Cần trả`, số tiền.
   - **Bảng cân đối công nợ**: các giao dịch tối giản cần thực hiện dạng `A → B : số tiền`, kèm nút `Giải quyết nợ`.

### Lý do thiết kế

- **Thẻ tổng chi tiêu và thanh 3 nút nằm trên cùng** vì đây là màn làm việc chính của một nhóm: người dùng cần thấy nhóm đã chi bao nhiêu, rồi thêm khoản mới hoặc xử lý nợ ngay, không phải tìm.
- **Ba nút có ba mức nhấn khác nhau**: `Thêm chi` là hành động chính (nền đậm), `Giải quyết nợ` là hành động trả tiền (nhạt, có icon QR gợi ý chuyển khoản), `Nhắc nợ` là hành động phụ (trắng). Thứ tự này đưa việc hay làm nhất lên đầu.
- **Nút là thẻ có icon** thay vì nút chữ dẹt để dễ bấm bằng ngón tay và nhận ra nhanh hơn trên màn hình nhỏ.
- **Bỏ FAB ở màn Chi tiết nhóm**: đã có nút `+ Thêm chi` ngay trên thanh thao tác, hai nút cùng làm một việc và FAB đè lên dòng cuối danh sách.
- **Dòng khoản chi tách hai số**: tổng khoản chi (trung tính) để biết khoản đó bao nhiêu, và phần ròng của bạn (có dấu, có nhãn) để biết bạn được nhận hay phải trả. Gộp làm một số thì mất một trong hai thông tin.
- **Thẻ tổng lấy số thật từ API** thay vì số minh họa, để người dùng tin con số khi quyết định thanh toán.
- **Chip ở thẻ tổng là số dư của bạn, không phải chi bình quân.** Câu hỏi khi mở nhóm là "mình phải trả bao nhiêu trong nhóm này", chi bình quân không trả lời được điều đó.
- **Có hàng avatar thành viên và chi bình quân trên thẻ tổng**: cho biết ngay nhóm có ai và mỗi người "nên" chi bao nhiêu, để so sánh với số dư của mình.
- **Tách thành tab (`Khoản chi` / `Số dư` / `Thống kê` / `Nhật ký`)** vì mỗi góc nhìn trả lời một câu hỏi khác nhau: "đã chi gì" (Khoản chi), "ai nợ ai" (Số dư), "chi vào đâu" (Thống kê), "ai đã làm gì" (Nhật ký). Gộp chung sẽ làm màn hình quá dài và lẫn lộn.
- **Số dư từng thành viên đứng trước bảng cân đối**: trước tiên người dùng cần biết mỗi người đang ở đâu, rồi mới cần biết nên trả ai cho ai.
- **Bảng cân đối hiện giao dịch tối giản** (`A → B : số tiền`) thay vì danh sách mọi cặp nợ. Với n người, số cặp nợ có thể rất nhiều; thu gọn xuống số lần chuyển ít nhất giúp mỗi nhóm chỉ cần vài lần thanh toán là xong, và đó là lý do chính người dùng dùng ứng dụng thay vì tự tính trên giấy.
- **Nút `Giải quyết nợ` nằm ngay trên từng dòng giao dịch** để bấm từ chỗ đang xem sang luồng thanh toán với số tiền đã điền sẵn, không phải nhập lại.
- **Dòng của chính mình được gắn nhãn "Bạn"**: người dùng hay tìm mình đầu tiên trong danh sách, nên nhãn này giảm bước đọc.

### Luồng thao tác

| Người dùng làm | Kết quả |
|---|---|
| Bấm `+ Thêm chi` | Form thêm chi tiêu, nhóm đã điền sẵn → Lưu → tổng chi, số khoản chi và số dư cập nhật |
| Bấm `Nhắc nợ` | Chọn thành viên đang nợ mình → gửi nhắc nợ (hiện đang là "Tính năng đang được phát triển") |
| Bấm `Giải quyết nợ` (nút trên) | Mở danh sách các khoản bạn đang nợ trong nhóm → chọn một khoản → màn thanh toán QR |
| Gõ vào ô tìm kiếm | Lọc khoản chi theo mô tả; tổng cộng cập nhật theo kết quả lọc |
| Bấm nút lọc | Lọc theo trạng thái, người trả, khoảng thời gian |
| Chuyển tab `Khoản chi` | Danh sách khoản chi của nhóm; bấm một khoản để xem; bấm icon sửa (chỉ khoản do chính bạn tạo) để chỉnh |
| Chuyển tab `Thống kê` | Biểu đồ chi tiêu theo danh mục, theo thành viên |
| Chuyển tab `Nhật ký` | Lịch sử hoạt động: thêm/sửa/xoá khoản chi, thanh toán, thành viên vào/rời nhóm |
| Bấm một thành viên trong "Số dư từng thành viên" | Xem chi tiết khoản chi đã trả / phải chịu của thành viên đó trong nhóm |
| Bấm `Giải quyết nợ` trên một dòng `Bạn → X` | Mở màn thanh toán cho đúng khoản đó (QR + số tiền điền sẵn) → `Đã thanh toán` → chờ X xác nhận → dòng biến mất khỏi bảng cân đối |
| Bấm nút back | Quay về màn trước (Trang chủ hoặc Nhóm của tôi) |

> Nút `Giải quyết nợ` trên từng dòng chỉ hiện ở các dòng mà **bạn là người trả**. Ở dòng `X → Bạn`, nút thay bằng `Nhắc nợ` / `Xác nhận đã nhận`.

### Sơ đồ luồng

```mermaid
flowchart TD
    D["Chi tiết nhóm - tab Số dư"] --> B1["Bấm + Thêm chi"] --> E1["Form thêm chi, nhóm điền sẵn"] --> E2["Lưu"] --> E3["Cập nhật tổng chi, số dư"] --> D
    D --> B2["Bấm Giải quyết nợ - nút trên"] --> S0["Chọn khoản đang nợ"] --> S1
    D --> B3["Bấm + Thêm chi"] --> E1
    D --> BN["Bấm Nhắc nợ"] --> N1["Chọn thành viên đang nợ mình"] --> N2["Gửi nhắc nợ"]
    D --> B8["Tìm kiếm / lọc khoản chi"] --> D
    D --> B4["Chuyển tab"] --> T{"Tab nào?"}
    T -- "Khoản chi" --> T1["Danh sách khoản chi → xem / sửa / xoá"]
    T -- "Thống kê" --> T2["Biểu đồ theo danh mục, thành viên"]
    T -- "Nhật ký" --> T3["Lịch sử hoạt động nhóm"]
    D --> B5["Bấm một thành viên"] --> M["Khoản đã trả / phải chịu của thành viên"]
    D --> B6["Bấm một dòng trong Bảng cân đối"] --> K{"Ai là người trả?"}
    K -- "Bạn → X" --> S1["Màn QR, số tiền điền sẵn"] --> S2["Bấm Đã thanh toán"] --> S3["Chờ X xác nhận"] --> S4["Dòng biến mất khỏi bảng"] --> D
    K -- "X → Bạn" --> R{"Đã nhận tiền?"}
    R -- Chưa --> N2
    R -- Rồi --> R1["Bấm Xác nhận đã nhận"] --> S4
    D --> B7["Bấm back"] --> BK["Về Trang chủ / Nhóm của tôi"]
```

---

## Sơ đồ điều hướng tổng quát

```mermaid
flowchart TD
    Home[1. Trang chủ] -->|Segment Nhóm của tôi / Xem tất cả| Groups[2. Nhóm của tôi]
    Home -->|Bấm nhóm| Detail[4. Chi tiết nhóm - Số dư]
    Home -->|Cần nhận / Bạn nợ| Friends[3. Bạn bè - Tổng kết nợ]
    Home -->|Thanh toán| Settle[Giải quyết nợ - QR]
    Groups -->|Segment Bạn bè| Friends
    Groups -->|Xem chi tiết| Detail
    Friends -->|Giải quyết nợ| Settle
    Friends -->|Nhắc nợ| Notify[Gửi thông báo nhắc nợ]
    Detail -->|Giải quyết nợ| Settle
    Detail -->|Nhắc nợ| Notify
    Home & Groups & Friends -->|FAB +| AddExpense[Thêm chi tiêu]
    Detail -->|+ Thêm chi| AddExpense
    Home & Groups -->|Tạo nhóm| CreateGroup[Tạo nhóm] --> Detail
    Settle -->|Đã thanh toán| Confirm[Chờ người nhận xác nhận]
```
