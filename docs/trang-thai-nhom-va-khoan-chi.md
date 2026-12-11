# Nhóm và khoản chi trong hệ thống

Tài liệu giải thích hai khái niệm trung tâm của ứng dụng là **nhóm** và **khoản chi**: chúng là gì, có những trạng thái nào, chuyển trạng thái khi nào, và ai được làm gì.

---

## 1. Nhóm

### 1.1. Nhóm là gì

Nhóm là **một không gian chi tiêu chung** của nhiều người, ví dụ "Du lịch Đà Lạt 3 ngày" hay "Phòng trọ 302". Mỗi nhóm chứa:

- **Thành viên:** những người cùng chia tiền.
- **Khoản chi:** các lần ai đó trả tiền cho cả nhóm.
- **Thanh toán:** các lần thành viên chuyển tiền trả nợ cho nhau.
- **Nhật ký:** mọi thay đổi trong nhóm, chỉ được ghi thêm, không sửa, không xóa.

Hệ thống có hai loại nhóm:

| Loại | Dùng khi | Đặc điểm |
| --- | --- | --- |
| **Nhóm thường** | Người dùng chủ động tạo nhóm cho một chuyến đi, một phòng trọ… | Có tên, có chủ nhóm, hiện ở tab **Nhóm** |
| **Nhóm ẩn** | Ghi khoản chi với một vài người bạn mà không muốn lập nhóm (ví dụ hai người đi cà phê) | Hệ thống tự tạo, mỗi tập người có đúng một nhóm ẩn. Không có chủ nhóm, không rời được. Người dùng chỉ thấy các khoản này ở tab **Chi riêng**, không thấy "nhóm" |

### 1.2. Vai trò trong nhóm

| Vai trò | Ai | Quyền riêng |
| --- | --- | --- |
| **Chủ nhóm** | Người tạo nhóm, hoặc người được chuyển quyền | Sửa thông tin và cài đặt nhóm, thêm/xóa thành viên, duyệt yêu cầu vào nhóm, quản lý link mời và lịch định kỳ, lưu trữ / bỏ lưu trữ nhóm, chuyển quyền chủ nhóm |
| **Thành viên** | Người được thêm vào hoặc tự vào qua link/mã QR | Thêm khoản chi, sửa/xóa khoản chi **do mình tạo**, thanh toán, xem số dư và nhật ký, rời nhóm |

Mỗi nhóm thường luôn có **đúng một** chủ nhóm.

### 1.3. Trạng thái nhóm

| Trạng thái | Ý nghĩa | Được làm | Không được làm |
| --- | --- | --- | --- |
| **Đang diễn ra** (`ACTIVE`) | Nhóm đang được dùng | Mọi thao tác: thêm khoản chi, thanh toán, thêm/bớt thành viên… | — |
| **Đã lưu trữ** (`ARCHIVED`) | Nhóm đã xong việc, chỉ giữ lại để xem | Xem khoản chi, số dư, nhật ký | Mọi thao tác ghi: thêm/sửa/xóa khoản chi, thêm/xóa thành viên, đổi tên nhóm… |

```mermaid
stateDiagram-v2
    [*] --> DangDienRa: Người dùng tạo nhóm<br/>(trở thành chủ nhóm)
    DangDienRa --> DaLuuTru: Chủ nhóm lưu trữ<br/>khi KHÔNG còn ai nợ ai
    DaLuuTru --> DangDienRa: Chủ nhóm bỏ lưu trữ

    DangDienRa: Đang diễn ra
    DaLuuTru: Đã lưu trữ (chỉ xem)
```

| Chuyển | Ai làm | Điều kiện |
| --- | --- | --- |
| Tạo nhóm → **Đang diễn ra** | Bất kỳ người dùng nào | Người tạo tự trở thành chủ nhóm |
| **Đang diễn ra → Đã lưu trữ** | Chủ nhóm | **Số dư của mọi thành viên phải bằng 0**, tức là không còn ai nợ ai |
| **Đã lưu trữ → Đang diễn ra** | Chủ nhóm | Không có điều kiện |

Nhóm không bị xóa. Lưu trữ là cách "đóng" một nhóm mà vẫn giữ toàn bộ lịch sử.

### 1.4. Quy tắc thành viên

| Việc | Điều kiện |
| --- | --- |
| Thêm thành viên | Chủ nhóm thêm từ danh sách bạn bè, hoặc người khác tự vào qua link/mã QR (nếu nhóm bật "cần duyệt" thì chủ nhóm phải duyệt) |
| Xóa thành viên | Chỉ chủ nhóm; **số dư của người bị xóa phải bằng 0** và người đó không còn dính khoản chi chưa đủ đồng thuận (mục 2.2) |
| Rời nhóm | **Số dư của mình phải bằng 0** và không còn khoản chi chưa đủ đồng thuận mà mình là người tạo hoặc người cần đồng thuận. Chủ nhóm mà nhóm còn người khác thì phải **chuyển quyền chủ nhóm trước** |

Điều kiện "số dư bằng 0" bảo đảm không ai rời đi khi còn nợ hoặc còn được nợ. Khoản chi chưa đủ đồng thuận chưa nằm trong số dư, nên phải xử lý xong (đồng thuận, sửa hoặc xóa) trước khi rời nhóm; lưu trữ nhóm cũng vậy.

---

## 2. Khoản chi

### 2.1. Khoản chi là gì

Khoản chi ghi lại **một lần một người trả tiền cho cả nhóm**. Mỗi khoản chi gồm:

- **Tên** (ví dụ "Ăn tối"), số tiền, **người trả**, ngày chi.
- **Cách chia**, theo một trong ba kiểu:
  - **Chia đều:** chia đều cho những người được chọn.
  - **Theo số tiền:** ghi cụ thể mỗi người bao nhiêu.
  - **Theo phần trăm:** mỗi người chịu bao nhiêu phần trăm.
- Thông tin thêm: mô tả, danh mục, ảnh hóa đơn.

Ví dụ: An trả 300.000 đ tiền ăn tối, chia đều cho An, Bình, Chi. Mỗi người chịu 100.000 đ, nên Bình và Chi mỗi người nợ An 100.000 đ.

Số tiền luôn là số nguyên đồng. Nếu chia không hết, phần lẻ được phân bổ theo quy tắc cố định để tổng các phần luôn đúng bằng số tiền của khoản chi, không lệch một đồng.

### 2.2. Trạng thái khoản chi

Khoản chi mới chưa tính vào số dư ngay. **Mọi người liên quan phải đồng thuận trước**: những người chịu một phần tiền (lớn hơn 0 đ) và người trả. Người tạo nằm trong số đó thì coi như đã đồng thuận sẵn. Ai không đồng thuận phải ghi lý do.

| Trạng thái | Ý nghĩa | Có tính vào số dư | Người tạo được làm |
| --- | --- | --- | --- |
| **Chờ đồng thuận** (`PENDING_APPROVAL`) | Còn người chưa trả lời | **Không** | Sửa mọi thông tin, xóa |
| **Bị từ chối** (`REJECTED`) | Có ít nhất một người không đồng thuận (kèm lý do) — khoản chi được trả về người tạo | **Không** | Sửa mọi thông tin, xóa |
| **Đang hiệu lực** (`ACTIVE`) | Mọi người liên quan đã đồng thuận, chưa có lần trả nợ nào trong nhóm được hoàn tất kể từ đó | Có | Sửa mọi thông tin, xóa |
| **Đã khóa** (`LOCKED`) | Trong nhóm đã có một lần trả nợ hoàn tất, nên số tiền của khoản này được "chốt" | Có | **Chỉ sửa tên, mô tả, danh mục, ảnh hóa đơn.** Không sửa số tiền, người trả, ngày chi, cách chia. Không xóa |
| **Đã xóa** (`DELETED`) | Người tạo đã xóa khoản chi | **Không** | Không thao tác gì thêm |

Chỉ khoản **Đang hiệu lực** và **Đã khóa** mới được tính vào số dư nhóm, số nợ từng người, tổng chi, thống kê và gợi ý thanh toán.

```mermaid
stateDiagram-v2
    [*] --> ChoDongThuan: Thành viên thêm khoản chi<br/>(có người khác cần đồng thuận)
    [*] --> HieuLuc: Thành viên thêm khoản chi<br/>(chỉ mình người tạo liên quan)
    ChoDongThuan --> HieuLuc: Người cuối cùng đồng thuận
    ChoDongThuan --> BiTuChoi: Một người không đồng thuận<br/>(kèm lý do)
    BiTuChoi --> ChoDongThuan: Người từ chối đổi ý,<br/>hoặc người tạo sửa tiền / cách chia / người trả
    HieuLuc --> ChoDongThuan: Người tạo sửa tiền /<br/>cách chia / người trả
    HieuLuc --> HieuLuc: Người tạo sửa tên, mô tả,<br/>danh mục, ảnh, ngày chi
    HieuLuc --> DaKhoa: Một thanh toán trong nhóm<br/>được xác nhận hoàn tất (tự động)
    ChoDongThuan --> DaXoa: Người tạo xóa
    BiTuChoi --> DaXoa: Người tạo xóa
    HieuLuc --> DaXoa: Người tạo xóa
    DaKhoa --> DaKhoa: Người tạo sửa tên / mô tả /<br/>danh mục / ảnh hóa đơn

    ChoDongThuan: Chờ đồng thuận
    BiTuChoi: Bị từ chối
    HieuLuc: Đang hiệu lực
    DaKhoa: Đã khóa
    DaXoa: Đã xóa
```

| Chuyển | Ai làm | Điều kiện |
| --- | --- | --- |
| Thêm → **Chờ đồng thuận** | Bất kỳ thành viên nào | Nhóm đang diễn ra và có người liên quan khác người tạo. Thêm được cả khi mất mạng; ứng dụng tự gửi lên khi có mạng lại |
| Thêm → **Đang hiệu lực** | Bất kỳ thành viên nào | Người tạo là người duy nhất liên quan (tự trả, tự chịu) |
| **Chờ đồng thuận → Đang hiệu lực** | Người cần đồng thuận | Người cuối cùng còn chờ bấm "Đồng thuận". Người tạo nhận thông báo |
| **Chờ đồng thuận → Bị từ chối** | Người cần đồng thuận | Bấm "Không đồng thuận" và **bắt buộc ghi lý do** (tối đa 500 ký tự). Người tạo nhận thông báo kèm lý do |
| **Bị từ chối → Chờ đồng thuận** | Người đã từ chối | Đổi ý, bấm "Đồng thuận" |
| Sửa tiền / cách chia / người trả | **Chỉ người tạo** | Mọi người phải đồng thuận lại từ đầu; khoản chi đang hiệu lực quay về **Chờ đồng thuận** và ra khỏi số dư cho tới khi đủ |
| Sửa tên, mô tả, danh mục, ảnh, ngày chi | **Chỉ người tạo** | Không đổi trạng thái đồng thuận. Nếu hai người cùng sửa một lúc, người lưu sau được báo "khoản chi đã thay đổi, hãy xem lại" thay vì ghi đè mất dữ liệu |
| **Đang hiệu lực → Đã khóa** | **Hệ thống tự động** | Ngay khi một thanh toán trong nhóm được xác nhận hoàn tất, **mọi** khoản chi đang hiệu lực của nhóm cùng bị khóa. Khoản đang chờ đồng thuận hoặc bị từ chối không bị khóa |
| **→ Đã xóa** | **Chỉ người tạo** | Khoản chi chưa bị khóa |
| Sửa khi **Đã khóa** | **Chỉ người tạo** | Chỉ các trường không ảnh hưởng đến tiền: tên, mô tả, danh mục, ảnh hóa đơn |

Đồng thuận và từ chối chỉ làm được khi có mạng. Khoản chi tạo trước khi có tính năng đồng thuận giữ nguyên trạng thái cũ.

Không có đường quay lại từ hai trạng thái cuối: khoản chi đã khóa không mở khóa được, khoản chi đã xóa không khôi phục được.

### 2.3. Vì sao phải khóa khoản chi

Khi Bình chuyển 100.000 đ trả An, số tiền đó được tính dựa trên các khoản chi tại thời điểm trả. Nếu sau đó ai đó sửa số tiền của khoản "Ăn tối" từ 300.000 đ thành 450.000 đ, số dư sẽ thay đổi ngược về quá khứ: Bình đã trả xong lại bỗng thành còn nợ, và người trong nhóm không biết tin vào con số nào.

Vì vậy, khi đã có tiền thật chuyển qua lại, các khoản chi cũ được chốt lại. **Muốn bù phần chênh lệch thì tạo một khoản chi mới**, ví dụ "Bù tiền ăn tối: 150.000 đ". Cách này giữ được lịch sử rõ ràng: ai cũng thấy đã có thêm một khoản bù, thay vì con số cũ âm thầm bị đổi.

### 2.4. Mọi thay đổi đều để lại dấu vết

Mỗi lần thêm, sửa, xóa khoản chi đều được ghi vào **nhật ký nhóm** kèm người làm, thời điểm, nội dung **trước và sau** khi đổi. Xóa khoản chi chỉ là đánh dấu "đã xóa": khoản đó không còn tính vào số dư nhưng vẫn nằm trong nhật ký. Nhờ vậy, khi có thắc mắc, cả nhóm luôn tra lại được chuyện gì đã xảy ra.

### 2.5. Trạng thái hiển thị khi mất mạng

Ngoài năm trạng thái trên máy chủ, một khoản chi làm lúc mất mạng còn hiện thêm nhãn trên máy người dùng:

| Nhãn | Ý nghĩa |
| --- | --- |
| **Chờ đồng bộ** | Đã lưu trên máy, chờ có mạng để gửi lên |
| **Đang gửi…** | Đang gửi lên máy chủ |
| **Chờ xóa** | Đã bấm xóa lúc mất mạng, chờ gửi lệnh xóa |
| **Xung đột** | Người khác đã sửa khoản này trong lúc mình mất mạng; người dùng chọn giữ bản nào |
| **Chưa lưu được lên máy chủ** | Máy chủ từ chối (ví dụ dữ liệu không hợp lệ); người dùng sửa rồi gửi lại |

Khi khoản chi đã lên máy chủ thành công, nhãn biến mất và khoản chi mang trạng thái thật (Đang hiệu lực, Đã khóa…).
