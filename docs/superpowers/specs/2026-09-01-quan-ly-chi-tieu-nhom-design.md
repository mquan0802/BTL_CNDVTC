# Thiết kế hệ thống: Ứng dụng quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm

**Ngày:** 2026-09-01 · **Cập nhật:** 2026-11-24 (đối chiếu mã nguồn — xem [Phụ lục A](#phụ-lục-a--hiện-trạng-triển-khai-2026-11-24))
**Loại tài liệu:** Đặc tả thiết kế (design spec)
**Bối cảnh:** Đồ án môn Lập trình di động — nhóm 5 người, 12–15 tuần
**Stack:** Flutter (mobile) · Kotlin (dịch vụ lắng nghe thông báo trên Android) · NestJS + PostgreSQL (backend) · VietQR · Redis (trong thiết kế, chưa dùng — xem Mục 8)

> Tài liệu này **không** bao gồm thiết kế cơ sở dữ liệu chi tiết (bảng, cột, khóa, index). Phần đó nằm ở [schema.md](schema.md), dựng từ mô hình khái niệm ở Mục 5.
>
> Đây là đặc tả **gốc**. Các thiết kế chi tiết theo tính năng viết sau (thanh toán, ngoại tuyến, cổng lắng nghe, cổng thông báo, định kỳ, nhắc nợ cá nhân…) được gom vào [thiết kế tổng thể](../../thiet-ke-tong-the.md). Chỗ nào mã nguồn đã làm khác đặc tả này được ghi ngay tại mục tương ứng (đoạn **Hiện trạng**) và tóm tắt ở [Phụ lục A](#phụ-lục-a--hiện-trạng-triển-khai-2026-11-24).

---

## 1. Vấn đề và mục tiêu

Sinh viên, người ở trọ chung, nhóm bạn đi du lịch thường xuyên phát sinh chi tiêu chung nhưng quản lý thủ công qua tin nhắn và ghi chép. Hệ quả: quên khoản đã chi, tính sai tiền, không biết ai đang nợ ai, tranh cãi khi đối chiếu, và không truy vết được về sau.

Hệ thống đặt ra bốn mục tiêu:

1. **Ghi nhận chính xác** mọi khoản chi chung và cách phân chia giữa các thành viên.
2. **Tính toán tự động** số tiền mỗi người phải trả hoặc được nhận, không để sai lệch dù chỉ một đồng.
3. **Tối thiểu hóa số lần chuyển tiền** cần thiết để cân bằng công nợ nhóm.
4. **Minh bạch và truy vết được**: mọi thay đổi tài chính đều để lại dấu vết không thể xóa.

Mục tiêu thứ tư là ràng buộc quan trọng nhất. Một ứng dụng cho phép sửa số tiền tùy tiện sẽ tạo ra nhiều tranh cãi hơn là nó giải quyết.

---

## 2. Phạm vi

### Trong phạm vi

Tạo và quản lý nhóm chi tiêu; kết bạn; ghi khoản với bạn bè mà không cần tạo nhóm (tab "Chi riêng", Mục 7.5); ghi nhận khoản chi với nhiều kiểu chia; tìm kiếm và lọc khoản chi; tính số dư và gợi ý thanh toán tối ưu; tổng nợ với từng bạn bè cộng dồn qua mọi nhóm chung (theo gợi ý thanh toán) kèm nhắc nợ; ghi nhận thanh toán (tự động qua webhook hoặc thủ công); chi tiêu định kỳ; chuyển quyền chủ nhóm; lưu trữ/bỏ lưu trữ nhóm và xuất bảng kê CSV/PDF; hoạt động được khi mất kết nối; thông báo đẩy và email; nhật ký nhóm bất biến; thống kê và biểu đồ; trang quản trị nội bộ chỉ-đọc.

**Đọc thông báo ngân hàng trên máy Android để đối soát tự động** (sửa 2026-10-16, QĐ-5): sinh mã VietQR quét được bằng app ngân hàng thật, rồi đọc thông báo biến động số dư để tự ghi nhận thanh toán. Giới hạn cứng của phạm vi này: **chỉ đọc thông báo đã hiện trên máy**, không gọi API ngân hàng, không truy cập tài khoản, không giữ tiền, không chuyển tiền.

### Ngoài phạm vi

Gọi API ngân hàng, truy cập tài khoản ngân hàng bằng thông tin đăng nhập, chuyển tiền tự động, thanh toán trực tuyến thương mại, quản lý đầu tư cá nhân. Hệ thống **không giữ tiền và không thực hiện giao dịch tài chính**; nó chỉ ghi nhận việc chuyển tiền đã xảy ra bên ngoài — kể cả khi việc ghi nhận đó là tự động qua thông báo ngân hàng.

### Hoãn sang "Hướng phát triển"

Nhận diện hóa đơn bằng ảnh hoặc giọng nói với AI; trợ lý AI giải đáp và lập kế hoạch; đa tiền tệ; tích hợp ví điện tử thật; hỗ trợ thành viên chưa có tài khoản.

---

## 3. Người dùng và vai trò

| Vai trò | Phạm vi | Quyền |
| --- | --- | --- |
| **Thành viên nhóm** (`MEMBER`) | Trong một nhóm | Xem toàn bộ chi tiêu và số dư của nhóm; tạo khoản chi; sửa/xóa khoản chi **do chính mình tạo** khi còn `ACTIVE`, và sửa mô tả, danh mục, ảnh hóa đơn của khoản chi mình tạo kể cả khi đã `LOCKED`; ghi nhận và xác nhận thanh toán; rời nhóm khi số dư bằng 0 |
| **Chủ nhóm** (`OWNER`) | Trong một nhóm | Toàn bộ quyền của `MEMBER`, cộng thêm: sửa thông tin nhóm, mời và xóa thành viên, tạo chi tiêu định kỳ, lưu trữ nhóm |
| **Quản trị hệ thống** | Toàn hệ thống | Trang web nội bộ **chỉ-đọc**: xem danh sách người dùng và nhóm, khóa tài khoản vi phạm, xem log hệ thống. **Không có quyền sửa dữ liệu tài chính của bất kỳ nhóm nào** |

Việc giới hạn quản trị viên ở mức chỉ-đọc là có chủ đích: nếu quản trị viên sửa được số tiền, nguyên tắc sổ bất biến ở Mục 6 mất hiệu lực.

---

## 4. Bảy quyết định thiết kế cốt lõi

Đây là các quyết định đã được chốt sau phân tích. Mọi thành viên phát triển cần hiểu và tuân thủ.

| # | Quyết định | Lý do |
| --- | --- | --- |
| **QĐ-1** | **Sổ nợ cấn trừ trong phạm vi từng nhóm**; ngoài ra có thêm **tổng nợ xuyên nhóm giữa hai người bạn — chỉ để hiển thị và nhắc nợ**, không phải một sổ nợ thứ hai | Mỗi nhóm vẫn là một sổ khép kín, luôn thỏa mãn `Σ số dư = 0`: dễ chứng minh đúng, dễ kiểm thử, dễ giải thích. Mọi `SETTLEMENT` vẫn thuộc đúng một nhóm và chỉ đổi số dư của nhóm đó, nên không có chuyện một lần trả tiền phải phân bổ ngược vào nhiều nhóm. Con số xuyên nhóm ở Mục 7.15 là một view tính lại mỗi lần gọi, **cộng các dòng gợi ý thanh toán giữa đúng hai người** (Mục 6.5) qua các nhóm chung; nó không được lưu và luôn khớp kế hoạch thanh toán của từng nhóm (sửa 2026-11-19, trước đó cộng song phương từng khoản chi và để lại nợ ảo) |
| **QĐ-2** | **Số dư ròng là nguồn sự thật**, không lưu quan hệ nợ theo từng cặp | Thanh toán tối ưu sinh ra giao dịch giữa hai người vốn không nợ nhau trực tiếp (A nợ B, B nợ C, A sẽ trả C dù A nợ B). Mô hình nợ theo cặp mâu thuẫn với chính tính năng này |
| **QĐ-3** | **Khoản chi bị khóa sau khi phát sinh thanh toán**; sửa sai bằng khoản chi mới, không sửa bản ghi cũ | Nếu sửa được khoản chi sau khi người khác đã chuyển tiền dựa trên số dư cũ, hệ thống tạo ra tranh chấp mới. Ghi thêm chứ không ghi đè là cách kế toán chuẩn giải quyết việc này, và nó không cần thực thể nào mới: sai ở đâu thì tạo một **khoản chi mới** ghi rõ trong mô tả rằng nó bù cho khoản nào. Không có loại bút toán điều chỉnh riêng, không có tham chiếu ngược, và **không có số tiền âm ở bất kỳ đâu** |
| **QĐ-4** | **Mọi thành viên nhóm phải là tài khoản đã đăng ký** | Đơn giản hóa mô hình dữ liệu và luồng xác thực. Đánh đổi: người chưa cài ứng dụng không thể tham gia nhóm — bù lại bằng luồng mời qua QR và deep link thật mượt |
| **QĐ-5** *(sửa 2026-10-16)* | **Tích hợp thanh toán bằng cổng lắng nghe thông báo ngân hàng trên máy Android**, kèm đường lui xác nhận thủ công. Thay cho Mock Payment Gateway ở bản trước | Cổng giả trình diễn được kiến trúc webhook nhưng tiền là tiền giả, nên ca "chuyển sai số tiền" và "tiền về muộn" chỉ là diễn. Cổng lắng nghe giữ **nguyên vẹn ba lớp phòng vệ** (ký HMAC, chống trùng, chống phát lại) trong khi tiền là **tiền thật** chuyển qua VietQR. Hệ thống vẫn **không giữ tiền, không gọi API ngân hàng, không chuyển tiền** — chỉ đọc thông báo đã hiện trên máy. Đặc tả đầy đủ: [spec cổng lắng nghe](2026-10-16-cong-lang-nghe-thong-bao-ngan-hang-design.md) |
| **QĐ-6** | **Kiến trúc monolith modular + worker nền qua hàng đợi** | Phù hợp nhóm 5 người trong 12–15 tuần. Thể hiện được kiến thức hàng đợi và xử lý bất đồng bộ mà không tiêu tốn thời gian cho hạ tầng microservices |
| **QĐ-7** | **Mọi số tiền là số nguyên VND, lưu bằng kiểu `decimal`; giá trị đi qua tầng ứng dụng dưới dạng chuỗi và chỉ được chuyển thành số ở tầng service** (có thể mở rộng sang quy đổi các đơn vị tiền tệ khác nếu có thời gian) | Số thực dấu phẩy động gây sai lệch tích lũy. Với hệ thống tài chính, sai một đồng là sai. `decimal` của PostgreSQL là số thập phân chính xác tuyệt đối chứ không phải dấu phẩy động, và driver trả nó về JavaScript dưới dạng chuỗi nên không tầng trung gian nào kịp ép về `double`. Nhờ tầng lưu trữ vẫn giữ kiểu số, cơ sở dữ liệu tự kiểm tra được ràng buộc, cộng dồn và sắp xếp đúng — xem Mục 6.6 |

---

## 5. Mô hình khái niệm

Các thực thể nghiệp vụ và ý nghĩa của chúng. **Cấu trúc bảng cụ thể do nhóm phát triển tự thiết kế.**

```mermaid
erDiagram
    USER ||--o{ FRIENDSHIP : "kết bạn"
    USER ||--o{ GROUP_LABEL : "tự tạo nhãn riêng"
    USER ||--o{ GROUP_MEMBER : "tham gia"
    GROUP ||--o{ GROUP_MEMBER : "gồm"
    GROUP_LABEL }o--o{ GROUP : "phân loại (riêng tư)"
    GROUP ||--o{ EXPENSE : "phát sinh"
    GROUP ||--o{ SETTLEMENT : "ghi nhận thanh toán"
    GROUP ||--o{ LEDGER_ENTRY : "nhật ký bất biến"
    GROUP ||--o{ RECURRING_RULE : "chi tiêu định kỳ"
    EXPENSE ||--|{ EXPENSE_SHARE : "phân chia thành"
    GROUP_MEMBER ||--o{ EXPENSE_SHARE : "chịu phần"
    SETTLEMENT ||--o| PAYMENT_INTENT : "đối soát qua"
```

**Ý nghĩa nghiệp vụ của từng thực thể:**

- **USER** — tài khoản đăng nhập bằng Google. Định danh duy nhất toàn hệ thống.
- **FRIENDSHIP** — quan hệ bạn bè hai chiều, có trạng thái chờ chấp nhận. Dùng để mời vào nhóm nhanh.
- **GROUP_LABEL** — nhãn phân loại nhóm, **thuộc sở hữu riêng của từng người dùng và chỉ người đó nhìn thấy**. Cùng một nhóm có thể được A gắn nhãn "Du lịch" và B gắn nhãn "Bạn cấp 3". Có biểu tượng và màu tùy chọn.
- **GROUP** — nhóm chi tiêu: tên, ảnh, loại, chủ nhóm, trạng thái hoạt động hoặc đã lưu trữ.
- **GROUP_MEMBER** — tư cách thành viên của một người dùng trong một nhóm, kèm vai trò `OWNER` hoặc `MEMBER`, thời điểm tham gia và rời nhóm. **Mọi tính toán tài chính tham chiếu tới bản ghi này, không tham chiếu trực tiếp tới USER** — nhờ đó người rời nhóm vẫn giữ nguyên lịch sử.
- **EXPENSE** — một khoản chi: nhóm, người đã trả, số tiền, mô tả, thời điểm chi, kiểu chia, ảnh đính kèm, trạng thái.
- **EXPENSE_SHARE** — phần một thành viên phải chịu trong một khoản chi. Tổng các phần **luôn bằng đúng** số tiền khoản chi.
- **SETTLEMENT** — một lần chuyển tiền giữa hai thành viên: người trả, người nhận, số tiền, phương thức, trạng thái, **người tạo**, thời điểm xác nhận. Bản ghi `PENDING` do người trả tự khởi tạo để thanh toán qua cổng VietQR, hoặc `AWAITING_CONFIRMATION` khi trả thủ công ngoài hệ thống (Mục 7.5).
- **PAYMENT_INTENT** — yêu cầu thanh toán do hệ thống sinh ra kèm mã tham chiếu duy nhất và mã QR, dùng để đối soát sự kiện ngân hàng với đúng khoản thanh toán. Một settlement có thể có **nhiều** payment intent theo thời gian (mã hết hạn hoặc bị người dùng thu hồi để tạo mã mới), nhưng **tối đa một mã đang còn hiệu lực** tại một thời điểm — xem Mục 7.5.
- **BANK_RULE** — cấu hình cho một kênh thông báo của một ngân hàng: tên gói ứng dụng, biểu thức trích số tiền vào và ra, biểu thức trích mã tham chiếu. Thêm ngân hàng mới là thêm một dòng dữ liệu, không sửa mã nguồn.
- **LISTENER_DEVICE** — danh tính của một thiết bị được phép gửi sự kiện ngân hàng về máy chủ, để ký HMAC và để thu hồi theo từng máy khi mất điện thoại — độc lập với phiên đăng nhập.
- **LEDGER_ENTRY** — bản ghi nhật ký **chỉ thêm, không sửa, không xóa**: ai làm gì, lúc nào, dữ liệu trước và sau. Toàn nhóm nhìn thấy.
- **RECURRING_RULE** — quy tắc chi tiêu định kỳ: chu kỳ, người phụ trách, cách chia mặc định, và cờ cho biết có cần xác nhận số tiền trước khi sinh khoản chi hay không.

**Mọi thuộc tính mang ý nghĩa số tiền** — số tiền khoản chi, phần chia của từng thành viên, số tiền thanh toán, số tiền của quy tắc định kỳ — đều dùng kiểu `decimal` với phần thập phân bằng 0 theo QĐ-7, và đi qua tầng ứng dụng dưới dạng chuỗi. Quy ước biểu diễn, ràng buộc phía cơ sở dữ liệu và điểm chuyển đổi được quy định ở Mục 6.6.

Ngoài các thực thể phía máy chủ ở trên, **ứng dụng di động còn có kho dữ liệu cục bộ riêng** để phục vụ chế độ ngoại tuyến: bản sao dữ liệu đã tải và hàng đợi thao tác chờ đồng bộ. Cấu trúc phần bản sao dữ liệu đã chốt ở thiết kế G3-6 (`2026-10-04-g3-6-offline-read-design.md`, Mục 4); cấu trúc hàng đợi thuộc G3-7.

Để thiết bị chỉ cần kéo phần đã thay đổi, `NHÓM`, `KHOẢN CHI` và `THANH TOÁN` mỗi bảng mang thêm một số **`revision`**: nhóm giữ bộ đếm, mỗi lần một khoản chi hoặc thanh toán của nhóm được tạo hay sửa thì bộ đếm tăng 1 và bản ghi đó mang số mới. Số này do trigger cơ sở dữ liệu cấp, theo đúng thứ tự commit (Mục 7.14). Đừng nhầm với `version` của khoản chi — `version` là số riêng từng khoản chi để khóa lạc quan khi sửa (Mục 7.4), `revision` là số chung của cả nhóm để đồng bộ.

---

## 6. Lõi nghiệp vụ: số dư và tối ưu thanh toán

### 6.1 Số dư không được lưu trữ

Số dư của một thành viên là **hàm thuần túy** tính lại từ dữ liệu gốc mỗi khi cần:

```
số_dư(m) = Σ(khoản chi m đã trả)
         − Σ(phần m phải chịu)
         − Σ(thanh toán m đã nhận)
         + Σ(thanh toán m đã trả)
```

Số dư dương nghĩa là nhóm đang nợ người đó; số dư âm nghĩa là người đó đang nợ nhóm.

**Chú ý dấu của hai hạng tử thanh toán.** Nhận tiền **giảm** phần nhóm còn nợ mình, nên nó mang dấu trừ; trả tiền **giảm** phần mình còn nợ nhóm, nên nó mang dấu cộng. Đảo hai dấu này là lỗi dễ mắc và hậu quả nặng: số dư sẽ *phân kỳ* thay vì tiến về 0. Ví dụ A trả 100.000 chia đôi với B (A `+50.000`, B `−50.000`), rồi B trả A 50.000 — với dấu đúng cả hai về `0`; với dấu ngược, A thành `+100.000` và B thành `−100.000`, càng thanh toán càng xa nhau.

Việc không lưu số dư loại bỏ hoàn toàn nguy cơ dữ liệu mâu thuẫn — trạng thái tính toán không bao giờ lệch khỏi dữ liệu gốc vì nó không tồn tại độc lập. Nếu về sau phát sinh vấn đề hiệu năng, giải pháp là bộ nhớ đệm có khóa vô hiệu, **không phải** cột số dư ghi trong bảng.

### 6.2 Bất biến bắt buộc

Năm điều kiện sau phải đúng tại **mọi thời điểm**, và được kiểm chứng bằng kiểm thử tự động:

1. `Σ(EXPENSE_SHARE.số_tiền) = EXPENSE.số_tiền` — với mọi khoản chi, kiểm tra ngay khi tạo.
2. `Σ(số_dư của mọi thành viên trong nhóm) = 0` — với mọi nhóm, tại mọi thời điểm.
3. **Thực hiện hết mọi giao dịch do Mục 6.5 gợi ý thì số dư của *từng* thành viên bằng 0**, không chỉ tổng bằng 0. Bất biến 2 một mình không đủ: một công thức sai dấu ở 6.1 vẫn cho tổng bằng 0 trong khi từng số dư phân kỳ đối xứng, nên phải kiểm cả hai.
4. **Thanh toán chỉ triệt tiêu nghĩa vụ, không bao giờ tạo ra nghĩa vụ mới.** Mọi nghĩa vụ trong nhóm sinh ra từ `EXPENSE`; `SETTLEMENT` chỉ làm nghĩa vụ đã có tiến về 0. Hệ quả trực tiếp của bất biến này là giới hạn số tiền thanh toán ở Mục 7.5.
5. Mọi số tiền là số nguyên không âm, đơn vị VND, lưu bằng kiểu `decimal` với phần thập phân bằng 0 và đi qua tầng ứng dụng dưới dạng chuỗi (Mục 6.6).

### 6.3 Quy tắc phân bổ đồng lẻ

Chia 100.000đ cho 3 người không ra số nguyên. Quy tắc cố định: chia phần nguyên cho tất cả, **phần dư dồn hết cho người đã trả tiền**.

> 100.000 ÷ 3 → người trả chịu **33.334**, hai người còn lại chịu **33.333**. Tổng đúng bằng 100.000.

Lý do dồn cho người trả: họ là người chủ động chi, việc chịu thêm vài đồng lẻ dễ được chấp nhận hơn là một quy tắc ngẫu nhiên.

**Trường hợp trả hộ (Mục 7.4): người trả không nằm trong danh sách chia.** Khi đó người trả không có phần chia nào để nhận phần dư — phần dư dồn cho **người đầu tiên trong danh sách chia**, theo đúng thứ tự dữ liệu gửi lên (cố định, không ngẫu nhiên, để cùng một yêu cầu luôn cho cùng một kết quả). Người này không hề trả tiền nhưng lại gánh thêm 1 vài đồng do làm tròn, nên **giao diện hiển thị khoản chi phải chú thích rõ khoản chênh lệch này** (ví dụ ghi chú nhỏ cạnh phần chia của người đó) để tránh gây hiểu lầm là tính sai.

### 6.4 Ba kiểu chia tiền

| Kiểu | Đầu vào | Kiểm tra hợp lệ |
| --- | --- | --- |
| **Chia đều** | Danh sách người tham gia | Ít nhất một người |
| **Số tiền cụ thể** | Số tiền cho từng người | Tổng phải **bằng đúng** số tiền khoản chi, sai thì báo lỗi |
| **Theo phần trăm** | Tỷ lệ cho từng người | Tổng phải **bằng đúng 100%**, sai thì báo lỗi; phần dư sau quy đổi dồn cho người trả |

**Hiện trạng:** Kiểu **Theo suất** (`SHARE`: nhập số tiền từng người, phần còn lại về người trả) đã **bỏ hẳn** ngày 2026-11-24 vì gần như trùng *Số tiền cụ thể*. Migration `RemoveShareSplit` đổi khoản chi cũ sang `EXACT` (phần chia đã lưu vốn cộng đủ tổng), lịch tự động sang `EXACT` (phần còn lại cộng cho người trả), lịch cần xác nhận sang chia đều và **tạm dừng** để chủ nhóm sửa lại; ràng buộc `CHECK` không còn nhận `SHARE`. Mobile vẫn mở được khoản/thao tác chờ cũ kiểu `SHARE` (dạng *Tùy chỉnh*), máy chủ thì trả lỗi nếu gửi lên.

Hệ thống **không tự điều chỉnh** dữ liệu sai. Tổng phần trăm bằng 99% là lỗi đầu vào, phải trả về lỗi cho người dùng, không được im lặng làm tròn.

### 6.5 Thuật toán tối ưu số lần thanh toán

Bài toán: cho vector số dư của các thành viên (tổng bằng 0), tìm tập giao dịch ít nhất để đưa mọi số dư về 0.

```mermaid
flowchart TD
    A["Tính số dư mọi thành viên"] --> B{"Còn ai số dư khác 0?"}
    B -->|Không| Z["Xong: nhóm đã cân bằng"]
    B -->|Có| C["Tách 2 danh sách:<br/>con nợ (số dư âm)<br/>chủ nợ (số dư dương)"]
    C --> D["Chọn con nợ nợ nhiều nhất<br/>và chủ nợ được nợ nhiều nhất"]
    D --> E["Số tiền giao dịch =<br/>min(trị tuyệt đối số dư con nợ, số dư chủ nợ)"]
    E --> F["Sinh gợi ý: con nợ chuyển cho chủ nợ"]
    F --> G["Trừ số tiền khỏi cả hai số dư"]
    G --> B
```

**Ví dụ đúng như yêu cầu đề bài:** A nợ B 100.000, B nợ C 100.000. Số dư thực tế là `A: −100.000`, `B: 0`, `C: +100.000`. Thuật toán sinh đúng **một** giao dịch `A → C: 100.000`, thay vì hai lần chuyển tuần tự qua B.

**Đặc tính cần nêu rõ trong báo cáo:** thuật toán tham lam này cho ra **tối đa n−1 giao dịch** với nhóm n người (so với tối đa n(n−1)/2 nếu trả theo từng cặp). Bài toán tìm số giao dịch tối thiểu tuyệt đối là **NP-hard** (quy về bài toán phân hoạch tập hợp), nên đây là **thuật toán xấp xỉ**, không phải tối ưu tuyệt đối. Trình bày trung thực điểm này thể hiện hiểu biết thuật toán tốt hơn là tuyên bố "tối ưu".

Danh sách gợi ý này được **tính lại mỗi lần hiển thị** và không lưu xuống đâu cả. Màn kế hoạch thanh toán còn hiển thị các khoản thanh toán đang chờ xử lý (Mục 7.5). Thuật toán ở mục này không biết gì về các khoản đang chờ đó và không cần biết.

**Gợi ý thanh toán không được lưu vào cơ sở dữ liệu.** Chúng được tính lại mỗi lần người dùng mở màn hình. Chỉ khi người dùng thực sự bấm thanh toán thì mới sinh bản ghi `SETTLEMENT`.

### 6.6 Biểu diễn và lưu trữ số tiền

QĐ-7 chốt ba điều tách rời nhau. **Giá trị** của tiền là số nguyên VND. **Kiểu lưu trữ** trong cơ sở dữ liệu là `decimal` — số thập phân chính xác tuyệt đối, không phải số dấu phẩy động. **Biểu diễn khi đi qua tầng ứng dụng** là chuỗi, và chỉ tầng service mới được biến chuỗi đó thành số để tính.

**Phía cơ sở dữ liệu.** Cột `decimal(20, 0)`: tối đa 20 chữ số, không chữ số thập phân — đủ chứa mọi số tiền VND có thể gặp mà vẫn nói rõ với người đọc lược đồ rằng trường này không có phần lẻ.

```sql
-- khoản chi, phần chia, thanh toán
amount DECIMAL(20, 0) NOT NULL CHECK (amount >= 0)
```

Giữ kiểu số ở tầng lưu trữ đem lại ba thứ mà một cột chuỗi không có: ràng buộc "không âm" viết thẳng bằng phép so sánh chứ không phải biểu thức chính quy; `SUM()`, `ORDER BY` và lọc theo khoảng giá trị chạy đúng và dùng được index; và mọi giá trị không phải số bị từ chối ngay tại lệnh ghi.

**Cạm bẫy phải chặn ở tầng trên.** `DECIMAL(20, 0)` **làm tròn âm thầm** thay vì báo lỗi: ghi `1.5` xuống cột này, PostgreSQL lưu thành `2` và không phát ra cảnh báo nào. Điều đó đi ngược nguyên tắc "không im lặng làm tròn" ở Mục 6.4, nên **DTO bắt buộc từ chối mọi số tiền có dấu thập phân trước khi chạm tới cơ sở dữ liệu** (QT-24). Ở đây cơ sở dữ liệu là lưới an toàn cuối cùng, không phải nơi kiểm tra chính.

**Vì sao biểu diễn ở tầng ứng dụng là chuỗi.** Driver `pg` trả cột `decimal` về JavaScript dưới dạng **chuỗi**, và đó là hành vi mặc định có chủ đích: `number` của JavaScript là số dấu phẩy động 64 bit, chỉ nguyên vẹn tới `2^53 − 1`, nên chuyển đổi tự động sẽ làm hỏng giá trị ngay tại biên mà không ai nhìn thấy. Ta không chống lại hành vi đó mà giữ nguyên chuỗi suốt chặng còn lại: repository → service → API → model Flutter.

**Quy ước biểu diễn.** Chuỗi số tiền hợp lệ chỉ gồm chữ số `0`–`9`: không dấu phân cách nghìn, không dấu thập phân, không khoảng trắng, không ký hiệu tiền tệ, không dạng mũ, và không có số 0 thừa ở đầu — `"0"` hợp lệ, `"007"` thì không. Không có giá trị âm ở bất kỳ đâu (QĐ-3). Dạng chuẩn hóa này giúp mỗi giá trị chỉ có đúng một cách viết, nhờ đó so sánh chuỗi và so sánh số luôn cho cùng kết quả.

**Phía tầng service.** Đây là **nơi duy nhất** được phép chuyển đổi và tính toán. Repository trả về chuỗi; service chuyển sang `BigInt` để cộng trừ, chia phần, netting; kết quả chuyển ngược về chuỗi bằng `.toString()` trước khi ghi xuống hoặc trả ra ngoài. Bắt buộc dùng `BigInt` chứ không dùng `number`, vì lý do đã nêu ở trên và vì với `BigInt`, phép `/` vốn đã là chia lấy phần nguyên còn `%` cho phần dư — khớp trực tiếp với quy tắc dồn đồng lẻ ở Mục 6.3.

**Phía API và ứng dụng di động.** Số tiền đi qua JSON dưới dạng chuỗi — `{ "amount": "100000" }`, không phải `{ "amount": 100000 }`. Một số trong JSON sẽ bị `JSON.parse` phía TypeScript và bộ giải mã JSON phía Dart tự động biến thành số thực. Phía Flutter giữ nguyên chuỗi trong model, chỉ chuyển sang `BigInt` khi cần tính hoặc khi định dạng để hiển thị.

**Truy vấn tổng hợp.** Vì cột là kiểu số, module thống kê (Mục 7.9) và bộ lọc khoản chi (Mục 7.11) viết truy vấn bình thường, không cần ép kiểu:

```sql
SELECT SUM(amount) FROM expenses WHERE group_id = $1;
SELECT * FROM expenses WHERE group_id = $1 ORDER BY amount DESC;
```

Kết quả của `SUM` cũng trở về dưới dạng chuỗi như mọi giá trị `decimal` khác, và service xử lý nó bằng `BigInt` y hệt các trường tiền còn lại.

---

## 7. Đặc tả chức năng

### 7.1 Xác thực

Đăng nhập bằng **Google Sign-In**. Hệ thống cấp access token thời hạn **15 phút** và refresh token thời hạn **7 ngày**.

Yêu cầu bắt buộc về refresh token:

- **Xoay vòng (rotation):** mỗi lần dùng refresh token để lấy access token mới, refresh token cũ bị vô hiệu và cấp token mới.
- **Thu hồi khi đăng xuất:** đăng xuất phải **xóa refresh token phía máy chủ** (khỏi Redis hoặc đánh dấu đã thu hồi), không chỉ xóa trên thiết bị. Nếu thiếu bước này, nút đăng xuất chỉ có tác dụng hình thức còn token vẫn sống đủ 7 ngày.
- **Đăng xuất mọi thiết bị:** thu hồi toàn bộ refresh token của người dùng, dùng chung cơ chế trên.

Bổ sung một **đường đăng nhập demo bằng email và mật khẩu**, chỉ dành cho các tài khoản seed sẵn. Mục đích: giảng viên có thể tự thử ứng dụng, và buổi bảo vệ không phụ thuộc vào việc mạng có truy cập được Google hay không.

**Chống dò mật khẩu (đã triển khai 2026-11-15).** Hai endpoint đăng nhập (`POST /auth/google`, `POST /auth/demo`) giới hạn **10 lần mỗi phút theo địa chỉ IP** (lấy `cf-connecting-ip` nếu có), quá mức trả 429 *"Bạn thử đăng nhập quá nhiều lần, vui lòng đợi 1 phút rồi thử lại"*. Bộ đếm nằm trong bộ nhớ một tiến trình — chạy nhiều instance thì phải chuyển sang kho đếm dùng chung.

**Hiện trạng.** Refresh token lưu trong bảng `refresh_tokens` của PostgreSQL (không dùng Redis); xoay vòng và thu hồi khi đăng xuất đã có. API "đăng xuất mọi thiết bị" đã có, ứng dụng chưa có nút.

### 7.2 Kết bạn và mời vào nhóm

**Quyết định cập nhật (thay cho bản nháp token/QR ban đầu).** Gửi lời mời kết bạn **trực tiếp bằng userId**, giống Facebook: lời mời ở trạng thái PENDING và **không hết hạn**, tồn tại tới khi được chấp nhận, từ chối, hoặc một trong hai bên xóa bạn. Bỏ hẳn cơ chế token dùng chung/QR ban đầu vì hai lý do: (1) ngay cả mô hình Locket cũng không kết bạn ngay khi quét — vẫn tạo ra một lời mời chờ xác nhận, nên token không né được bước chấp nhận; (2) việc mời người **chưa cài ứng dụng** qua link công khai là một bài toán khác (chuỗi cài-đặt-trễ, App Links/Universal Links), tách riêng ở phần "Mời vào nhóm" bên dưới.

**Kết bạn qua deep link cá nhân.** Mỗi tài khoản có một deep link cố định (đã triển khai dưới dạng link https `<PUBLIC_URL>/api/v1/l/friend/<userId>` — trang trung gian chuyển sang `splitmate://app/friend/<userId>` để mở ứng dụng, bấm được trong Zalo/Messenger/SMS; lời mời nhóm tương tự với `/l/invite/<token>`) — tĩnh, dùng lại được, không hết hạn, vì `userId` (UUID) đã đủ dài để không đoán được nên không cần mã hóa hay token riêng. Khi quét/mở link, ứng dụng hiện trước thông tin công khai của người đó (tên, ảnh đại diện) kèm nút "Thêm bạn bè"; bấm nút này gọi đúng luồng gửi lời mời kết bạn ở trên — không có API hay bảng dữ liệu riêng cho "link mời".

**Chia sẻ liên kết kết bạn.** Nút chia sẻ mở một bảng chọn kênh (SMS, Zalo, "Khác"...) thay vì luôn dùng share sheet của hệ điều hành. Danh sách kênh và cách mở từng kênh **lấy từ dữ liệu do quản trị viên cấu hình** (Mục 7.10), không viết cứng trong ứng dụng — thêm một kênh mới không cần sửa mã nguồn hay phát hành lại ứng dụng. Ứng dụng chỉ biết sẵn ba kiểu hành vi chung:

- `url_template` — mở một URL dựng từ mẫu, thay `{link}` bằng liên kết đã mã hóa URL. Ví dụ SMS `sms:?body={link}`, Telegram `https://t.me/share/url?url={link}`.
- `copy_then_open` — sao chép liên kết vào clipboard rồi mở URL, kèm hướng dẫn dán thủ công. Dành cho các ứng dụng không nhận nội dung chia sẻ từ bên ngoài, điển hình là Zalo (`zalo://`) — Zalo không cung cấp API chia sẻ kèm nội dung công khai cho bên thứ ba.
- `system_share` — mở share sheet của hệ điều hành.

Nếu mở URL thất bại (máy không cài ứng dụng tương ứng), ứng dụng lùi về share sheet của hệ điều hành. Giới hạn của cách làm này: một kênh cần kiểu hành vi thực sự mới (ví dụ bắt buộc tích hợp SDK riêng của một ứng dụng) vẫn phải sửa mã nguồn — nhưng phần lớn ứng dụng nhắn tin phổ biến đều rơi vào một trong ba kiểu trên.

**Nhận lời mời (đã triển khai).** Lời mời đang chờ hiện ở đầu tab **Bạn bè** với hai nút Chấp nhận / Từ chối; thông báo `FRIEND_REQUEST` mở thẳng tab này.

**Xóa bạn:** thực hiện im lặng, **không thông báo** cho người bị xóa. Mọi dữ liệu liên quan được giữ nguyên: các nhóm chung vẫn hoạt động bình thường, công nợ giữa hai người không bị ảnh hưởng, lịch sử không thay đổi. Xóa bạn chỉ gỡ quan hệ trong danh bạ.

**Mời vào nhóm** theo ba đường: trưởng nhóm thêm trực tiếp từ danh sách bạn bè, chia sẻ **deep link** của nhóm, hoặc cho quét **mã QR**. Deep link và QR khác nhau ở mức độ kiểm soát, nên khác nhau ở bước vào nhóm:

|  | Deep link | Mã QR |
| --- | --- | --- |
| Ai lấy được để chia sẻ | Mọi thành viên đang hoạt động | Chỉ trưởng nhóm tạo |
| Vào nhóm | Gửi **yêu cầu vào nhóm**, trưởng nhóm **duyệt** hoặc từ chối | **Vào thẳng**, không cần duyệt |
| Hạn dùng | Không hết hạn | Trưởng nhóm đặt khi tạo, tối đa 30 ngày |
| Vô hiệu hóa | Trưởng nhóm **tạo lại** link, link cũ mất hiệu lực ngay | Trưởng nhóm **thu hồi** từng mã |
| Số lượng | Mỗi nhóm đúng một link đang dùng | Nhiều mã cùng lúc, ví dụ mỗi sự kiện một mã |

Lý do tách như vậy: deep link là kênh mở — ai cầm được cũng chuyển tiếp được cho người khác, kể cả người không liên quan — nên cần trưởng nhóm duyệt từng người. Mã QR do trưởng nhóm tự tạo, đặt hạn và thu hồi được, nên hành động tạo mã đã là sự đồng ý của trưởng nhóm.

**Hiện trạng (2026-11-15) — bước vào nhóm theo cấu hình nhóm, không theo loại lời mời.** Mã nguồn đã bỏ cách tách ở bảng trên: nhóm có cấu hình `joinApproval` (`REQUIRED` / `AUTO`, công tắc *"Cần duyệt yêu cầu vào nhóm"* của trưởng nhóm) áp dụng cho **cả** deep link lẫn mã QR. `REQUIRED` thì mọi người mở lời mời đều tạo **yêu cầu vào nhóm**; `AUTO` thì vào thẳng. Khi có yêu cầu mới, trưởng nhóm nhận thông báo `GROUP_JOIN_REQUEST` và duyệt/từ chối ngay trong màn chi tiết nhóm. Người đã có yêu cầu chờ mà vào thẳng bằng đường khác thì yêu cầu tự được dọn. Hạn dùng, tạo lại link và thu hồi mã QR vẫn đúng như bảng.

Cả hai đều mang một **token ngẫu nhiên** trong URL, không mang `groupId` trần: nếu dùng `groupId`, ai cầm được id nhóm (từ log, ảnh chụp màn hình...) cũng xem được thông tin nhóm và trưởng nhóm không có cách nào tắt đi. Token cho phép vô hiệu hóa bất cứ lúc nào.

**Xem trước không cần đăng nhập, vào nhóm thì bắt buộc.** Mở link hay quét QR khi chưa đăng nhập vẫn thấy được tên, ảnh và số thành viên của nhóm (không thấy danh sách thành viên), để người dùng biết mình đang được mời vào đâu trước khi quyết định đăng nhập. Bấm "Gửi yêu cầu vào nhóm" (deep link) hoặc "Vào nhóm" (QR) mà chưa đăng nhập thì ứng dụng chuyển tới màn đăng nhập, đăng nhập xong **quay lại đúng lời mời đó** để hoàn tất thao tác.

Vì mọi thành viên bắt buộc phải có tài khoản (QĐ-4), luồng mời cần được đầu tư kỹ: người **chưa cài ứng dụng** bấm link hay quét QR phải được đưa tới cửa hàng ứng dụng, và sau khi cài và đăng nhập lần đầu thì **mở lại đúng lời mời đó** — vào thẳng nhóm với QR, gửi yêu cầu với deep link. Đây là hạng mục bắt buộc của Mốc 2, không phải tùy chọn.

### 7.3 Nhãn nhóm

Người dùng tự tạo nhãn với tên, biểu tượng và màu để gom nhóm theo mục đích cá nhân — ví dụ nhãn "Du lịch" chứa nhóm "Đà Lạt tháng 3" và "Phú Quốc tháng 7".

Nhãn **thuộc sở hữu riêng và chỉ chủ sở hữu nhìn thấy**. Cùng một nhóm có thể được mỗi người gắn nhãn khác nhau mà không ảnh hưởng lẫn nhau.

**Hiện trạng (2026-11-24, đã triển khai).** Backend: `GET/POST /labels`, `PATCH/DELETE /labels/:id`, `POST/DELETE /groups/:id/labels/:labelId`; trùng tên trong nhãn của cùng một người trả 409 *"Bạn đã có nhãn cùng tên"*; `GET /groups` trả kèm `labels` của mình trên từng nhóm. Ứng dụng:

- **Tạo nhóm:** ô *Loại nhóm* chọn từ nhãn của mình (mặc định *Không gắn nhãn*, có nút *Tạo nhãn mới*); tạo nhóm xong thì gắn luôn. Gắn hỏng thì nhóm vẫn được tạo, ứng dụng báo gắn lại sau. Danh sách loại cố định trước đây (*Du lịch, Ăn uống…*) chỉ để hiển thị và không lưu, đã bỏ.
- **Gắn/gỡ trên một nhóm** (Cài đặt nhóm → *Nhãn của bạn*, hoặc nhấn giữ thẻ nhóm): tick/bỏ tick rồi bấm **Lưu** mới gọi máy chủ; bỏ tick + Lưu chỉ gỡ nhãn **khỏi nhóm đó**. Bảng này không có nút xóa.
- **Quản lý nhãn** (danh sách nhóm → nút *Nhãn ▾* → *Quản lý nhãn…*): tạo nhãn không cần nhóm nào, và là nơi duy nhất **xóa hẳn** nhãn (gỡ khỏi mọi nhóm, có hộp xác nhận).
- **Lọc:** nút dropdown *Nhãn ▾* cạnh ô tìm kiếm, chọn một nhãn mỗi lần. Danh sách nhãn trong dropdown gom từ nhãn trên các nhóm **đã lưu ở máy**, nên lọc được cả khi ngoại tuyến; nhãn chưa gắn nhóm nào thì không có trong dropdown. Thẻ nhóm hiện tối đa 3 nhãn và "+N".
- Mỗi nhãn có tên (≤ 50 ký tự) và một trong 6 màu; **chưa dùng biểu tượng** (cột `icon` có nhưng ứng dụng bỏ qua), chưa đổi tên/đổi màu. Sửa nhãn cần mạng.
- Không phân trang (`GET /labels`, `GET /groups` trả đủ) và **chưa giới hạn số nhãn mỗi người**.

### 7.4 Khoản chi

Tạo khoản chi trong một nhóm gồm: mô tả, số tiền, người đã trả, thời điểm chi, danh mục, ảnh hóa đơn đính kèm (tùy chọn), và cách chia theo một trong bốn kiểu ở Mục 6.4.

Cho phép **tạo khoản chi hộ người khác** (A ghi nhận "B đã trả tiền taxi"). Trường hợp này hệ thống ghi rõ trong nhật ký ai là người nhập liệu và **thông báo cho người được ghi là đã trả tiền**. Nếu sai, người đó tự sửa khi khoản chi còn `ACTIVE`, hoặc tạo một khoản chi mới để bù khi nó đã `LOCKED`.

**Vòng đời khoản chi:**

```mermaid
stateDiagram-v2
    [*] --> ACTIVE: Tạo khoản chi
    ACTIVE --> ACTIVE: Sửa (người tạo, còn ACTIVE)
    ACTIVE --> DELETED: Xóa (người tạo, còn ACTIVE)
    ACTIVE --> LOCKED: Nhóm phát sinh thanh toán hoàn tất
    LOCKED --> LOCKED: Sửa mô tả, danh mục, ảnh (vào nhật ký)
    LOCKED --> [*]: Sửa số tiền sai bằng khoản chi mới
    DELETED --> [*]
```

**Khóa những khoản chi nào.** Khi một thanh toán trong nhóm chuyển sang trạng thái hoàn tất, **mọi khoản chi đang ở `ACTIVE` tại thời điểm đó** của nhóm chuyển sang `LOCKED`. Lý do: số dư là con số tổng hợp từ toàn bộ khoản chi, nên người trả tiền đã trả dựa trên tất cả chúng, không thể tách riêng khoản nào. Khoản chi tạo **sau** thời điểm thanh toán vẫn ở `ACTIVE` cho tới lần thanh toán hoàn tất kế tiếp.

**Khóa những trường nào.** `LOCKED` chỉ chặn các trường **làm đổi số dư**: số tiền, kiểu chia, người đã trả, danh sách người phải chịu, và việc xóa. Những trường không ảnh hưởng một đồng nào — **mô tả, danh mục, ảnh hóa đơn** — vẫn sửa được, và mọi lần sửa đều vào nhật ký nhóm. Khóa cả những trường này không bảo vệ thêm được gì mà chỉ khiến một lỗi chính tả sống mãi; giữ chúng mở còn cho phép người dùng sửa mô tả của khoản chi sai để trỏ sang khoản chi bù nó.

Khoản chi bị xóa được đánh dấu xóa mềm và vẫn hiện trong nhật ký; nó chỉ ngừng tham gia vào tính toán số dư.

**Hiện trạng giao diện (2026-11-14).** Chạm một khoản chi mở bảng chi tiết (phần chia từng người, mô tả, ảnh hóa đơn phóng to được). Nút **Sửa khoản chi** chỉ hiện cho người tạo và chỉ khi khoản còn `ACTIVE`; khoản `LOCKED` ghi *"Đã khóa — không sửa được nữa"*. Máy chủ vẫn cho sửa mô tả/danh mục/ảnh của khoản `LOCKED` đúng QT-16, nhưng giao diện chưa mở lối vào — đây là chỗ lệch cần sửa ở phía ứng dụng, không phải đổi quy tắc.

**Chia đều (2026-11-24).** Mặc định chọn cả nhóm, có nút *Chọn tất cả / Bỏ chọn tất cả*; bỏ chọn hết thì giữ trống (lưu sẽ báo lỗi phần chia) thay vì tự chọn lại cả nhóm như trước. Ở form mở từ Trang chủ, đổi nhóm thì danh sách người chia đổi theo nhóm mới.

**Sửa sai số tiền của một khoản chi đã `LOCKED`.** Không có đường nào sửa được con số cũ, kể cả chủ nhóm. Nhóm có hai lựa chọn, và tài liệu này cố ý không ép lựa chọn nào:

- **Giải quyết ngoài ứng dụng** — hai bên tự đưa lại tiền cho nhau. Hệ thống không biết và không cần biết.
- **Tạo một khoản chi mới**, mô tả nói rõ nó bù cho khoản nào. Ghi **thiếu** thì khoản chi bù giữ nguyên người trả cũ. Ghi **thừa** thì đảo vai: người trước đó được ghi là đã trả nay trở thành người **phải chịu** phần chênh, còn người bị tính dư là người trả.

> A ghi 500.000 chia đều cho A, B, C, D — mỗi người chịu 125.000. Thực tế chỉ 300.000, đáng lẽ mỗi người chịu 75.000. Khoản chi bù: **B trả 50.000, một mình A chịu**; tương tự cho C và D. Nợ của mỗi người với A giảm về đúng 75.000.

Cách này giữ được điều quan trọng nhất: số tiền **luôn dương**, và mọi nghĩa vụ vẫn sinh ra từ `EXPENSE` chứ không từ `SETTLEMENT` (bất biến 4, Mục 6.2). Cố ý **không** làm loại "bút toán điều chỉnh" riêng có tham chiếu ngược và số tiền âm — nó thêm một cột khóa ngoại, một nhánh hiển thị và một ngoại lệ cho ràng buộc không âm, đổi lấy đúng một thứ là cái mũi tên vẽ trên giao diện, thứ mà mô tả của khoản chi bù đã nói được.

**Không có bình luận và không có phản đối.** Hệ thống cố ý dừng lại ở số liệu tài chính: ghi nhận khoản chi, chia tiền, tính số dư, gợi ý và ghi nhận thanh toán. Việc các thành viên trao đổi, tranh luận hay thuyết phục nhau là chuyện xảy ra **ngoài ứng dụng** — thêm luồng bình luận và cơ chế phản đối vào đây là kéo đồ án sang nghiệp vụ mạng xã hội, vốn không phục vụ mục tiêu nào của nó. Khi số liệu sai, ứng dụng cung cấp các đường **ghi thêm bản ghi** để số dư khớp lại — khoản chi bù ở trên, và yêu cầu thanh toán ở Mục 7.5 — chứ không cung cấp nơi để tranh luận về nó.

**Chống ghi đè bằng dữ liệu cũ (khóa lạc quan).** Mỗi khoản chi mang một số phiên bản, tăng sau mỗi lần sửa. Yêu cầu cập nhật phải gửi kèm số phiên bản mà người dùng đang xem; nếu số này không khớp với số hiện tại trong cơ sở dữ liệu, hệ thống từ chối và báo "khoản chi này đã thay đổi kể từ lúc bạn mở nó, hãy xem lại".

Cần nói rõ cơ chế này **không** dùng để phân xử giữa hai người, vì theo QT-06 chỉ có đúng **một** người được ghi vào một khoản chi là người tạo ra nó. Thứ nó chặn là **chính người đó ghi đè bằng một bản dữ liệu đã cũ**. Số phiên bản không đo thời gian, nó đo độ ôi của dữ liệu, nên ba tình huống dưới đây đều rơi vào nó dù không có ai tranh chấp với ai:

- **Đồng bộ ngoại tuyến (Mục 7.14)** — ca thống trị, và là lý do chính đáng nhất để giữ cơ chế này. Thiết bị mất mạng ở quán ăn, người dùng sửa khoản chi, hai tiếng sau mới đồng bộ; trong khoảng đó bản trên máy chủ đã đổi. Đây là hành vi bình thường của tính năng ngoại tuyến chứ không phải sự cố hiếm.
- **Hai thiết bị của cùng một người** — điện thoại và web, hoặc máy cũ còn đăng nhập.
- **Màn hình sửa mở quá lâu** — mở ra, bỏ điện thoại vào túi, rồi mới bấm Lưu trên dữ liệu đã ôi.

Không có cơ chế này, bản cũ sẽ đè lên bản mới mà không ai biết — với dữ liệu tài chính, đó là mất tiền im lặng. Giá phải trả gần bằng không: một cột số nguyên, và câu lệnh cập nhật kèm điều kiện `WHERE id = ? AND version = ?` rồi coi số dòng bị ảnh hưởng bằng 0 là xung đột.

Đừng nhầm nó với **khóa chống trùng** (QT-23): số phiên bản chặn *ghi đè dữ liệu cũ*, khóa chống trùng chặn *ghi hai lần cùng một thao tác* khi ứng dụng gửi lại. Hai cơ chế giải hai bài toán khác nhau và cần cả hai.

**Khóa chống trùng khi tạo khoản chi (đã triển khai).** `POST /groups/:id/expenses` nhận header `Idempotency-Key` **tùy chọn**, chuỗi 1–128 ký tự do thiết bị sinh **lúc xếp hàng thao tác** chứ không phải lúc gửi (Mục 7.14). Không gửi header thì hành vi như cũ, để các client khác không bị ảnh hưởng. Gửi lại cùng khóa của cùng người dùng thì máy chủ trả **khoản chi đã tạo lần trước**, không ghi thêm bản ghi, không ghi nhật ký và không gửi thông báo lần hai. Khóa đã thuộc người dùng khác thì nhận `409 IDEMPOTENCY_KEY_REUSED`. Dòng khóa được ghi trong **cùng transaction** với khoản chi — hoặc cả hai thành công, hoặc cả hai rollback — nên một yêu cầu bị từ chối vì lỗi nghiệp vụ không để lại khóa và vẫn gửi lại được sau khi điều kiện đổi. Hiện **chỉ** endpoint tạo khoản chi có khóa này, vì chỉ thao tác đó đi qua hàng đợi ngoại tuyến (Mục 7.14).

### 7.5 Ghi nhận thanh toán

**Bản chất của thanh toán nhóm (Settlement).** Thanh toán trong nhóm chỉ có một mục đích duy nhất: **triệt tiêu công nợ phát sinh từ các khoản chi tiêu chung (`EXPENSE`)** để đưa số dư (`balances`) của các thành viên về `0`. Mọi thanh toán đều do **người nợ (bên trả)** chủ động khởi tạo dựa trên các gợi ý tối ưu của hệ thống (Mục 6.5) hoặc theo mức nợ thực tế.

Hai đường ghi nhận luôn tồn tại song song, đều do người nợ khởi tạo:

**1. Đường tự động — Thanh toán trong hệ thống (VietQR thật + cổng lắng nghe thông báo ngân hàng):**
- Người nợ chọn khoản nợ trong danh sách gợi ý và bấm **"Thanh toán trong hệ thống"** (`POST /groups/:id/settlements/pay`).
- Hệ thống tạo bản ghi `SETTLEMENT` ở trạng thái `PENDING` (người trả là chính mình, phương thức ban đầu `MANUAL`), sau đó khởi tạo `PAYMENT_INTENT` chuyển phương thức sang `GATEWAY` và hiển thị mã QR **chuẩn EMVCo quét được bằng app ngân hàng thật**, chứa mã tham chiếu duy nhất (`ref_code` dạng `BTL` + 6 ký tự) đặt ở đầu nội dung chuyển khoản.
- Người nợ quét mã bằng app ngân hàng và chuyển tiền thật. **Không có nút giả lập** — cổng giả đã bị bỏ theo QĐ-5 sửa đổi.
- Thông báo biến động số dư hiện trên máy **người nhận** được dịch vụ lắng nghe (Kotlin, `NotificationListenerService`) đọc, lọc, rồi gửi về máy chủ kèm chữ ký HMAC-SHA256. Máy chủ kiểm **ba lớp phòng vệ** — chữ ký, dấu thời gian, khóa chống trùng — rồi tự động chuyển `SETTLEMENT` sang `COMPLETED` và khóa tất cả khoản chi `ACTIVE` của nhóm tại thời điểm đó (theo QĐ-3).
- Thông báo **trừ tiền** trên máy người trả cũng được đọc, nhưng chỉ đưa settlement sang `AWAITING_CONFIRMATION` để người trả thấy phản hồi ngay — **không bao giờ** tự chuyển sang `COMPLETED` (QT-28).

**Vòng đời mã QR và việc thu hồi.** Mỗi `PAYMENT_INTENT` có hạn **15 phút** (`expires_at`). Hết hạn, hoặc người dùng chủ động bấm **"Tạo mã mới"** trên màn QR, thì intent cũ bị **thu hồi** (`revoked_at`) và hệ thống sinh intent mới. Ràng buộc ở tầng dữ liệu là *unique theo settlement **chỉ trong các intent còn hiệu lực*** (`WHERE revoked_at IS NULL`), không phải unique vĩnh viễn — nhờ đó một settlement có nhiều mã theo thời gian nhưng không bao giờ có hai mã cùng sống.

Phải nói thẳng giới hạn của việc thu hồi, vì nó quyết định cách đọc mọi ca biên phía dưới: **chuỗi VietQR không thể bị vô hiệu hóa ở tầng kỹ thuật.** Chuỗi đó chỉ chứa mã ngân hàng, số tài khoản, số tiền và nội dung chuyển khoản — không có gì trỏ về máy chủ. App ngân hàng của người quét đọc chuỗi rồi gọi thẳng NAPAS, không hỏi hệ thống này câu nào. Thu hồi vì vậy chỉ tắt **hiển thị** và **trạng thái "đang chờ" của mã trong hệ thống**; ai đã chụp màn hình mã QR cũ vẫn chuyển tiền được. Hệ quả bắt buộc: tiền về mang mã đã thu hồi **vẫn được đối soát bình thường** (tra bằng `ref_code`, vốn unique toàn cục), chỉ ghi chú trong nhật ký rằng đó là mã cũ — từ chối tiền thật đã về là sai nặng hơn nhận muộn.

**2. Đường thủ công — Đã thanh toán ngoài hệ thống (Xác nhận 2 bước):** dành cho trường hợp người nợ đã chuyển khoản riêng hoặc trả tiền mặt bên ngoài.
1. Người nợ bấm **"Tôi đã chuyển"** (`POST /groups/:id/settlements/manual`). Bản ghi `SETTLEMENT` được tạo thẳng ở trạng thái `AWAITING_CONFIRMATION` với người trả là chính mình và phương thức `MANUAL`. Hệ thống gửi thông báo cho người nhận (chủ nợ).
2. Người nhận mở ứng dụng, thấy thông báo yêu cầu xác nhận. Người nhận bấm **"Xác nhận đã nhận"** -> bản ghi chuyển sang `COMPLETED` và tự động khóa các khoản chi `ACTIVE` trong nhóm; nếu bấm **"Từ chối"** -> bản ghi chuyển sang `REJECTED` và số dư không thay đổi. Người trả cũng có quyền bấm **"Hủy"** khi chưa hoàn tất. Đây là **đường lui bắt buộc** vừa giúp linh hoạt vừa đảm bảo tính an toàn, chống việc báo khống ngoài hệ thống.

---

#### Thay đổi thiết kế: Loại bỏ chức năng "Chủ nợ tạo yêu cầu thanh toán tay trong nhóm"

**Lỗi thiết kế ở phiên bản trước:**
Phiên bản trước cho phép một thành viên đang được nhóm nợ (chủ nợ) tự tạo một yêu cầu thanh toán (`createRequest`) trỏ tới thành viên đang nợ nhóm, lưu dưới dạng một dòng `SETTLEMENT (PENDING)`. Thiết kế này đã bộc lộ hai vấn đề nghiêm trọng:
1. **Xung đột nghiệp vụ và gây hiện tượng đảo nợ vô lý:** 
   - Ví dụ: B nợ nhóm 100.000đ, A tạo yêu cầu đòi B 100.000đ. Cùng lúc đó, hệ thống cũng đề xuất B chuyển 100.000đ để cân bằng nhóm.
   - B bấm thanh toán theo đề xuất của hệ thống (hoặc tự trả qua QR): giao dịch hoàn tất, số dư nhóm của B và A đã cân bằng về `0`.
   - Tuy nhiên, bản ghi yêu cầu thanh toán do A tạo thủ công vẫn đang treo ở trạng thái `PENDING`. Khi B tiếp tục bấm xác nhận yêu cầu này, hệ thống lại trừ tiếp số dư nhóm của B và cộng cho A $\rightarrow$ **dẫn đến hiện tượng đảo nợ vô lý (A bất ngờ trở thành người nợ B 100.000đ)**.
2. **Nhầm lẫn bản chất giữa công nợ nhóm và đòi nợ cá nhân:**
   - Yêu cầu thanh toán tay do người dùng chủ động tạo thường xuất phát từ việc cá nhân (chuyển nhầm tiền, vay mượn riêng ngoài nhóm kèm lý do cụ thể). Khoản tiền này **hoàn toàn không liên quan đến chi tiêu chung của nhóm** và không được phép làm sai lệch số dư nhóm.
   - Ràng buộc QT-17 của nhóm vô tình chặn việc đòi tiền hợp lệ: nếu số dư nhóm của B đang bằng `0`, hệ thống sẽ từ chối không cho A tạo yêu cầu đòi lại 100.000đ mà A đã chuyển nhầm cho B.

**Quyết định thiết kế mới:**
- **Đóng chức năng tạo yêu cầu thanh toán tay trong nhóm (`createRequest`):** Bảng `SETTLEMENT` của nhóm chỉ dành riêng cho việc tất toán công nợ nhóm do chính con nợ khởi tạo.
- **Giao diện Màn kế hoạch thanh toán:** Loại bỏ nút "Tạo yêu cầu thanh toán" và form chọn con nợ. Màn hình chỉ tập trung vào:
  1. *Gợi ý của hệ thống* (Settlement Suggestions từ thuật toán Mục 6.5).
  2. *Danh sách thanh toán đang chờ xử lý* (`AWAITING_CONFIRMATION` chờ người nhận duyệt, hoặc `PENDING` của luồng VietQR do người nợ tự khởi tạo).

---

#### Đã triển khai thay thế: Nhắc nợ cá nhân trong nhóm (2026-11-13)

Thay vì module `PersonalDebts` ở dưới, bản đã làm là **nhắc nợ cá nhân** — gọn hơn và không đụng số dư (đặc tả: [2026-11-13-nhac-no-ca-nhan-design.md](2026-11-13-nhac-no-ca-nhan-design.md)):

- **Mọi thành viên** bấm **Nhắc nợ** trong nhóm thì thấy những người đang nợ **chính mình**, định nghĩa là các dòng `toMemberId = tôi` trong gợi ý thanh toán của cả nhóm (Mục 6.5) — số tiền nhắc khớp đúng màn Kế hoạch thanh toán. `GET /groups/:id/debtors` phân trang theo số trang (mặc định 20).
- Chọn một, vài, hoặc **Nhắc tất cả** (`POST /groups/:id/debt-reminders` với `{ all: true }` để máy chủ tự tính lại danh sách). Kết quả trả từng người `sent` / `alreadyReminded` / `notOwing`, không báo "đã gửi" chung chung.
- Giới hạn **một lần mỗi ngày (giờ Việt Nam) cho mỗi cặp chủ nợ – người nợ**, bảo đảm bằng khóa chính `(creditor_member_id, debtor_member_id, sent_on)` của bảng `personal_debt_reminders` — đây là cách hiện thực QT-15.
- Bỏ nút "nhắc nợ cả nhóm" chỉ dành cho chủ nhóm. Lịch nhắc nợ tự động của chi tiêu định kỳ (Mục 7.6) giữ nguyên, với hạn mức riêng (một tin/người/nhóm/ngày); hai hạn mức không trừ vào nhau.

Không tạo bản ghi `SETTLEMENT` nào, nên không thể lặp lại lỗi đảo chiều nợ của yêu cầu thanh toán tay.

#### Đã triển khai: Ghi khoản ngoài nhóm bằng nhóm ẩn — tab "Chi riêng" (2026-11-18 → 11-19)

Nhu cầu ghi khoản với bạn bè mà không tạo nhóm (cho mượn, ăn chung lặt vặt) đã làm bằng **nhóm ẩn**, không theo module `PersonalDebts` bên dưới (đặc tả: [2026-11-18-nhom-an-no-ca-nhan-design.md](2026-11-18-nhom-an-no-ca-nhan-design.md), giao diện: [2026-11-19-ban-be-so-no-design.md](2026-11-19-ban-be-so-no-design.md)):

- Mỗi **tập người tham gia** là một nhóm `groups.kind = 'HIDDEN'`, khóa duy nhất `member_key` (các `user_id` sắp tăng dần); tạo ở lần ghi đầu, dùng lại về sau; tập thành viên cố định. Nhóm ẩn **không có chủ nhóm** (mọi người là `MEMBER`), nên các route `@RequireRole(OWNER)` tự trả 403; không rời được, không hiện trong danh sách nhóm.
- Vì về dữ liệu nó là một nhóm thường, mọi luồng tiền dùng lại nguyên vẹn: 3 kiểu chia, VietQR, cổng lắng nghe, xác nhận 2 bước, nhắc nợ, nhật ký, `LOCKED`, đồng bộ ngoại tuyến; số dư vẫn khép kín theo nhóm (QĐ-1).
- API `POST /hidden-groups` (tìm hoặc tạo nhóm ẩn cho một tập bạn bè), `GET /hidden-groups/expenses`, `GET /hidden-groups/debts`. Tab hiển thị tên **"Chi riêng"** (trong code là `debtBook`): thẻ tổng + danh sách khoản chi; trả nợ đi qua màn *Nợ với X* dùng chung với tab Bạn bè (Mục 7.15), trả theo từng nguồn (mỗi nhóm một dòng).

#### Không làm (thay bằng nhóm ẩn ở trên): Module "Đòi nợ cá nhân" ngoài nhóm (Personal Debts)

Phương án dưới đây giữ lại làm hồ sơ. Không chọn vì phải viết lại luồng QR, cổng lắng nghe và nhắc nợ cho một bảng riêng (phân tích ở Mục 2 của đặc tả 2026-11-18).

Để giải quyết nhu cầu đòi nợ riêng giữa hai cá nhân (ví dụ: chuyển nhầm tiền, vay riêng), hệ thống định hướng xây dựng một module độc lập **`PersonalDebts`** (hoặc `PaymentRequests`), tách biệt hoàn toàn khỏi Bounded Context của nhóm chi tiêu:

- **Thực thể độc lập `PERSONAL_DEBT`:**
  - `id`: UUID định danh.
  - `requester_user_id`: Người tạo yêu cầu đòi tiền.
  - `debtor_user_id`: Người nợ tiền.
  - `amount`: Số tiền cần đòi.
  - `reason`: Lý do đòi tiền (bắt buộc, ví dụ: *"Trả tiền chuyển nhầm tiền phòng"*).
  - `due_date`: Hạn thanh toán (tùy chọn).
  - `status`: `PENDING` | `PAID` | `DECLINED` | `CANCELLED`.
  - `payment_qr`: Mã VietQR cá nhân của người đòi tiền.
- **Nguyên tắc tách biệt:**
  - Hoạt động độc lập giữa hai người dùng (P2P), không phụ thuộc vào `group_id`.
  - **Không làm biến động số dư nhóm (`group_balances`)** và không gọi khóa khoản chi (`EXPENSE_LOCKED`).
  - Không bị chặn bởi trần công nợ nhóm QT-17.

---

**Giới hạn số tiền thanh toán nhóm (QT-17).** Để đảm bảo Bất biến 4 ở Mục 6.2 ("Thanh toán chỉ triệt tiêu nghĩa vụ, không bao giờ tạo ra nghĩa vụ mới"), mọi khoản thanh toán nhóm do người trả khởi tạo (dù thủ công hay qua QR) đều bị chặn trần:

```
số tiền thanh toán ≤ min( |số dư người trả|    nếu số dư đó âm,     ngược lại 0
                        ,  số dư người nhận   nếu số dư đó dương,  ngược lại 0 )
```

Quy tắc này ngăn chặn việc người trả thanh toán vượt quá số nợ thực tế của mình hoặc vượt quá số tiền người nhận được quyền nhận từ nhóm.

**Vòng đời bản ghi `SETTLEMENT` (đã cập nhật).** Năm trạng thái: `PENDING`, `AWAITING_CONFIRMATION`, `COMPLETED`, `REJECTED`, `CANCELLED`. Ba trạng thái sau là trạng thái cuối, và **chỉ `COMPLETED` ảnh hưởng số dư nhóm**.

| Từ | Hành động | Ai được làm | Sang |
| --- | --- | --- | --- |
| (mới) | tạo thanh toán thủ công (`createManual`) | người trả | `AWAITING_CONFIRMATION` |
| (mới) | tự khởi tạo thanh toán QR (`createSelfPay`) | người trả | `PENDING` |
| `PENDING` | bấm đã trả (`mark-paid`) | người trả | `AWAITING_CONFIRMATION` |
| `PENDING` | từ chối | người trả | `REJECTED` |
| `AWAITING_CONFIRMATION` | từ chối | người nhận | `REJECTED` |
| `AWAITING_CONFIRMATION` | xác nhận đã nhận | người nhận | `COMPLETED` |
| `PENDING` / `AWAITING_CONFIRMATION` | hủy | người tạo bản ghi (người trả) | `CANCELLED` |
| `PENDING` | sự kiện **tiền ra** trên máy người trả | hệ thống | `AWAITING_CONFIRMATION` |
| `PENDING` / `AWAITING_CONFIRMATION` | sự kiện **tiền vào** trên máy người nhận | hệ thống | `COMPLETED` |

Mọi thao tác chuyển trạng thái đều khóa dòng bản ghi (pessimistic write lock), đảm bảo hai thao tác đồng thời chỉ một thao tác thành công.

**Ma trận hai trục — `AWAITING_CONFIRMATION` là trạng thái quá cảnh, không chỉ là điểm dừng chờ người.** Khi nghe cả hai vế, một lần chuyển khoản thành công sinh ra **hai** sự kiện độc lập: tiền ra trên máy người trả, tiền vào trên máy người nhận. Hai trục chạy độc lập và hệ thống không có điểm hỏng duy nhất:

Câu hỏi của mỗi trục là **"cái máy đang chạy dịch vụ lắng nghe có nhận được thông báo của ngân hàng đó không"** — hỏi về *thiết bị*, không hỏi về *con người*. Mọi nguyên nhân đều gom về đúng câu đó: chưa cấp quyền, vuốt xóa thông báo, ROM dọn nền, máy chưa mở khóa sau khởi động lại, và **ứng dụng ngân hàng nằm trên máy khác** (người trả chuyển bằng điện thoại thứ hai, máy tính hoặc Internet Banking). Thêm một nguyên nhân mới chỉ là thêm một dòng vào danh sách đó, **không thêm nhánh nào vào hệ thống**.

| Máy người trả nghe được? | Máy người nhận nghe được? | Diễn biến |
| --- | --- | --- |
| ✅ | ✅ | `PENDING` → `AWAITING_CONFIRMATION` (ngay khi trừ tiền) → `COMPLETED` (khi tiền về). Người trả thấy phản hồi tức thì, không phải chờ độ trễ liên ngân hàng |
| ❌ | ✅ | `PENDING` → `COMPLETED` thẳng. Người trả không có phản hồi trung gian nhưng kết quả vẫn đúng |
| ✅ | ❌ | `PENDING` → `AWAITING_CONFIRMATION` rồi **dừng**. Người nhận bấm "Xác nhận đã nhận" như đường thủ công |
| ❌ | ❌ | Đúng bằng hệ thống thủ công hiện tại: người trả bấm "Tôi đã chuyển", người nhận xác nhận |

Vì vậy `AWAITING_CONFIRMATION` mang **hai nghĩa khác nhau** tùy ngữ cảnh: điểm dừng chờ người xác nhận (đường thủ công, hàng 3 và 4), hoặc trạng thái quá cảnh vài giây giữa lúc tiền rời tài khoản và lúc tiền về (hàng 1). Máy trạng thái không phân biệt hai nghĩa này và **không cần** thêm trạng thái thứ sáu kiểu `PROCESSING` — giao diện phân biệt bằng câu chữ, dữ liệu thì không.

**Một ca thường trực cần nói trước, không để phát hiện sau.** Nếu người trả chuyển khoản bằng máy khác thì trục tiền-ra **chết vĩnh viễn**, chứ không hỏng nhất thời như các nguyên nhân còn lại — mà quyền đọc thông báo trên máy họ vẫn báo "đã bật", nên hệ thống không thể dựa vào trạng thái quyền để biết. Cách phát hiện: dịch vụ lắng nghe ghi lại **đã từng thấy thông báo ngân hàng nào trên máy này chưa**; chưa từng thì màn QR đổi câu chữ, nhắc người trả rằng sẽ phải bấm xác nhận thủ công. Đây là **suy đoán để đổi lời nhắc**, không bao giờ dùng để chặn tạo mã QR.

Một hệ quả phải xử lý im lặng: nếu máy người trả mất mạng rồi gửi muộn, sự kiện **tiền ra** có thể tới **sau** khi settlement đã `COMPLETED`. Đây là đường chạy bình thường, không phải bất thường, nên hệ thống ghi nhận rồi bỏ qua **không cảnh báo**. Ngược lại, sự kiện **tiền vào** tới khi settlement đã ở trạng thái cuối thì **có cảnh báo** — đó mới là dấu hiệu chuyển tiền lần hai hoặc chuyển vào mã đã hủy.

**Thông báo:** Khi có thanh toán thủ công cần xác nhận, hệ thống gửi thông báo `SETTLEMENT_AWAITING_CONFIRMATION` (đẩy FCM + hộp thư) cho bên nhận; ngoài ra chi tiết nhóm có băng *"Có N thanh toán chờ bạn xác nhận"*. Màn Kế hoạch thanh toán chỉ hiện các gợi ý và thanh toán **có mình** (máy chủ vẫn tính gợi ý cho cả nhóm), kèm hai số *Bạn cần chuyển* / *Bạn sẽ nhận*.

**Màn "Bạn cần trả" (2026-11-14).** `GET /users/me/payables` gộp các dòng mình là người trả trong gợi ý thanh toán của **mọi** nhóm, sắp theo số tiền giảm dần, phân trang ở máy chủ; bấm một dòng mở Kế hoạch thanh toán của nhóm đó. Trang chủ tính *Cần nhận* / *Bạn nợ* / tổng số dư từ `myBalance` của từng nhóm — tiền giữa các nhóm không bù trừ cho nhau. Đặc tả: [2026-11-14-home-ban-can-tra-design.md](2026-11-14-home-ban-can-tra-design.md).

**Xử lý chuyển sai số tiền — và một mâu thuẫn trong bản trước đã được gỡ.** Bản trước yêu cầu đồng thời *"bản ghi bất biến, số tiền không bao giờ được cập nhật"* và *"luôn ghi nhận đúng số tiền thực nhận"*. Hai điều này không thể cùng đúng khi A yêu cầu 100.000đ mà chuyển về 95.000đ.

**Chốt:** thêm cột `settlements.actual_amount` cho phép NULL, số dư tính bằng `COALESCE(actual_amount, amount)`.

- `amount` giữ nguyên **số đã yêu cầu**, không bao giờ sửa — tính bất biến còn nguyên.
- `actual_amount` ghi **số thực nhận**, chỉ ghi **một lần** lúc chuyển sang `COMPLETED`, không bao giờ sửa lại.
- Thanh toán thủ công để `actual_amount` NULL, `COALESCE` tự rơi về `amount` — luồng cũ không đổi hành vi.
- Giao diện hiển thị được *"yêu cầu 100.000 · nhận 95.000"*, thứ mà việc ghi đè `amount` sẽ xóa mất vĩnh viễn.

Chuyển thiếu thì phần nợ còn lại tiếp tục nằm trong số dư nhóm; chuyển thừa thì số dư đảo chiều, phản ánh đúng thực tế.

### 7.6 Chi tiêu định kỳ

Chủ nhóm tạo quy tắc định kỳ cho các dịch vụ lặp lại như tiền mạng, tiền nước, tiền nhà.

Điểm mấu chốt: **số tiền của nhiều dịch vụ thay đổi theo tháng** (tiền điện, tiền nước). Do đó quy tắc định kỳ có hai chế độ:

- **Cần xác nhận** (mặc định cho dịch vụ biến động): đến hạn, hệ thống nhắc người phụ trách nhập số tiền thực. Chỉ khi xác nhận xong mới sinh khoản chi và tính công nợ.
- **Tự động** (cho dịch vụ cố định như tiền nhà, tiền mạng): đến hạn, hệ thống tự sinh khoản chi với số tiền đã định và thông báo cho cả nhóm.

**Hiện trạng (2026-11-10, đã triển khai).** Luồng chốt ở Phần B của [2026-11-10-chi-tieu-dinh-ky-hien-trang.md](2026-11-10-chi-tieu-dinh-ky-hien-trang.md): một nhóm có nhiều lịch; hai loại lịch **Khoản chi** và **Nhắc nợ**; chu kỳ ngày/tuần/tháng/năm (lịch nhắc nợ không có hằng ngày vì `DEBT_REMINDER` là thông báo bắt buộc); khoản chi tự động do **người phụ trách** đứng tên; thành viên trong cách chia rời nhóm hoặc nhóm bị lưu trữ thì lịch **tự tạm dừng** và báo chủ nhóm (`RECURRING_RULE_PAUSED`); chạy lại không bù kỳ đã lỡ; máy chủ tắt lâu chỉ tạo kỳ gần nhất. Vòng quét chạy mỗi phút bằng `@nestjs/schedule` trong cùng tiến trình API.

### 7.7 Thông báo

Thông báo đẩy qua Firebase Cloud Messaging(optional nếu đủ thời gian triển khai), kèm email cho các sự kiện quan trọng. Các sự kiện phát sinh thông báo: lời mời kết bạn, được thêm vào nhóm, có khoản chi mới liên quan tới mình, có người ghi nhận mình đã trả tiền, nhắc nợ, thanh toán được xác nhận, chi tiêu định kỳ đến hạn.

Người dùng bật tắt được từng loại thông báo. Chức năng nhắc nợ có **giới hạn tần suất** (mỗi cặp người tối đa một lần mỗi ngày) để tránh biến ứng dụng thành công cụ làm phiền.

**Hiện trạng (2026-11-15, đã triển khai theo [cổng thông báo](2026-10-23-cong-thong-bao-design.md)).** Đã có FCM; **chưa có email**. Mọi thông báo đi qua một cổng chung: **ngay sau khi transaction nghiệp vụ commit**, cổng ghi dòng hộp thư và dòng chờ đẩy vào PostgreSQL rồi đẩy FCM; bộ phát chạy nền quét mỗi 30 giây để nhặt dòng nào lỡ. Lỗi thông báo không bao giờ làm hỏng nghiệp vụ, và không có thông báo nào về dữ liệu đã rollback (đổi lại, tiến trình chết đúng giữa commit và lúc ghi thì mất một thông báo — chấp nhận được). 13 loại: `EXPENSE_CREATED`, `EXPENSE_PAID_BY_YOU`, `EXPENSE_UPDATED`, `SETTLEMENT_AWAITING_CONFIRMATION`, `SETTLEMENT_CONFIRMED`, `SETTLEMENT_REJECTED`, `FRIEND_REQUEST`, `GROUP_MEMBER_ADDED`, `GROUP_JOIN_REQUEST`, `DEBT_REMINDER` (bắt buộc, không tắt được), `RECURRING_EXPENSE_DUE`, `RECURRING_RULE_PAUSED`, `SYSTEM_ANNOUNCEMENT`. Mỗi loại có hạn đẩy (đa số 1 giờ, nhắc nợ 24 giờ, thông báo hệ thống 7 ngày) — quá hạn thì chỉ còn trong hộp thư. Tắt một loại chỉ tắt đẩy, hộp thư vẫn nhận.

### 7.8 Nhật ký nhóm

Ghi nhận mọi thao tác ảnh hưởng tới tài chính nhóm: tạo, sửa, xóa khoản chi; ghi nhận và xác nhận thanh toán; thêm và xóa thành viên; thay đổi quy tắc định kỳ.

Nhật ký là **chỉ thêm**: không có API sửa, không có API xóa, kể cả cho chủ nhóm và quản trị viên. Toàn bộ thành viên nhóm đều xem được.

### 7.9 Thống kê

Tổng chi tiêu của nhóm theo khoảng thời gian; phân bổ theo danh mục (biểu đồ tròn); diễn biến theo thời gian (biểu đồ cột hoặc đường); so sánh mức đóng góp giữa các thành viên; và ở cấp cá nhân, tổng chi tiêu của bản thân trên tất cả các nhóm.

**Hiện trạng (2026-11-24): chỉ có backend.** Đã có `GET /groups/:id/statistics/summary`, `…/by-category`, `…/timeline`, `…/by-member` và `GET /users/me/statistics`. Ứng dụng **chưa có màn thống kê**; tab *Thống kê* trong chi tiết nhóm trước đây chỉ hiện chữ *"Sắp ra mắt"* nên đã gỡ (chi tiết nhóm còn 3 tab: Khoản chi, Số dư, Nhật ký). Ứng dụng cũng chưa có danh mục khoản chi (Mục 7.4), nên biểu đồ theo danh mục chưa có dữ liệu để hiển thị.

### 7.10 Quản trị hệ thống

Trang web nội bộ, **chỉ-đọc** với dữ liệu tài chính: danh sách người dùng và nhóm, khóa hoặc mở khóa tài khoản vi phạm, xem log hệ thống và trạng thái hàng đợi. Không có bất kỳ chức năng nào cho phép sửa khoản chi, sửa số dư, hay xóa nhật ký của một nhóm.

**Lát cắt đầu tiên đã triển khai: cấu hình kênh chia sẻ.** Trước khi có toàn bộ trang quản trị nói trên, phần đầu tiên được xây là quản lý danh sách kênh chia sẻ liên kết kết bạn (Mục 7.2) — vì đây là chức năng nhỏ, độc lập, không đụng dữ liệu tài chính, phù hợp làm trước để có một khung admin dùng lại được.

- **Xác thực admin (tạm thời).** Hệ thống chưa có vai trò (`role`) hay bảng tài khoản admin riêng. Danh tính admin được xác định bằng **danh sách email cho phép** đọc từ biến môi trường (`ADMIN_EMAILS`), so khớp với email của người dùng đã đăng nhập JWT bình thường. Đây là lựa chọn có chủ đích cho quy mô nhỏ hiện tại, đánh đổi lấy việc không cần thêm migration hay luồng đăng nhập riêng.
  - *Đường mở rộng khi cần:* thêm cột `role` (`ADMIN`/`MEMBER`) vào bảng `users`, đổi phần kiểm tra bên trong `AdminGuard` từ so khớp email sang so khớp `role`, gán vai trò ban đầu cho các email trong danh sách cũ. Do `AdminGuard` chỉ có một hợp đồng duy nhất (ném lỗi 403 nếu không phải admin), các controller dùng guard này không cần sửa gì khi đổi cơ chế bên trong.
- **Giao diện quản trị nằm trong ứng dụng di động.** Ở lát cắt này chưa làm trang web quản trị (để dành cho phần quản trị đầy đủ). `GET /users/me` trả thêm cờ `isAdmin` (tính từ `ADMIN_EMAILS`); màn Hồ sơ chỉ hiện mục "Quản trị" khi cờ này bật. Admin đăng nhập ứng dụng như người dùng thường, nên không cần luồng đăng nhập riêng. Cờ `isAdmin` chỉ dùng để ẩn/hiện giao diện — quyền thật vẫn do `AdminGuard` kiểm tra ở máy chủ.
- **Dữ liệu.** Bảng `share_channels`: `id, key, label, icon_url, launch_type, url_template, enabled, sort_order`. `key` là mã định danh duy nhất, không đổi sau khi tạo. `launch_type` thuộc một trong ba kiểu ở Mục 7.2. Seed sẵn ba kênh: `sms` (`url_template`, `sms:?body={link}`), `zalo` (`copy_then_open`, `zalo://`), `other` (`system_share`).
- **Kênh cấu hình động.** Quản trị viên **tạo kênh mới** và **sửa** mọi thuộc tính (trừ `key`) ngay trên ứng dụng; thay đổi có hiệu lực với mọi người dùng ở lần mở bảng chia sẻ kế tiếp, không cần phát hành lại ứng dụng. Không có thao tác xóa — tắt kênh là đủ, và tránh xóa nhầm.
- **Kiểm tra dữ liệu khi lưu kênh** (vì mobile sẽ mở đúng URL này trên máy người dùng): kiểu `url_template` bắt buộc mẫu chứa `{link}`; kiểu `url_template` và `copy_then_open` bắt buộc có mẫu URL; từ chối các scheme `javascript:`, `data:`, `file:`; `icon_url` nếu có phải là URL `https`.
- **API.** `GET /share-channels` (người dùng thường, chỉ trả kênh đang bật, sắp theo `sort_order`) · `GET /admin/share-channels` (mọi kênh kể cả đang tắt) · `POST /admin/share-channels` · `PATCH /admin/share-channels/:id` (cập nhật một phần). Ba endpoint admin yêu cầu `AdminGuard`.
- **Các lát cắt đã thêm sau (tất cả nằm trong màn Quản trị của ứng dụng di động, cùng cơ chế `ADMIN_EMAILS` + `AdminGuard`):**
  - *Cài đặt ứng dụng* — tên, logo, màu chủ đạo (8 màu) áp cho mọi người dùng, không cần phát hành lại ([2026-11-08-admin-app-settings-design.md](2026-11-08-admin-app-settings-design.md)).
  - *Cấu hình ngân hàng* — quy tắc đọc thông báo `BANK_RULE` cho cổng lắng nghe (Mục 8.2), kèm **mã ngân hàng VietQR** (`bank_code`, thêm 2026-11-14): tài khoản nhận tiền của người dùng chỉ được chọn ngân hàng có quy tắc đang bật (`BANK_NOT_CONFIGURED` nếu không), để tiền trả cho họ luôn tự ghi nhận được.
  - *Thông báo hệ thống* — soạn **nháp**, **hẹn giờ** (vòng quét mỗi phút, trễ tối đa ~1 phút) hoặc **gửi ngay** tới mọi người dùng; không chọn nhóm người nhận, không thu hồi được ([2026-11-12-thong-bao-he-thong-nhap-hen-gio-design.md](2026-11-12-thong-bao-he-thong-nhap-hen-gio-design.md)).
  - *Phản hồi người dùng* — kho đánh giá 1–5 sao kèm nhãn và lời nhắn, lọc theo sao/nhãn, chỉ đọc ([2026-11-08-feedback-design.md](2026-11-08-feedback-design.md)).
  - Chưa có: danh sách người dùng, giao diện khóa người dùng (API `PATCH /admin/users/:id/status` đã có), quản lý danh sách admin, giao diện bật/tắt kênh thông báo (API đã có).

### 7.11 Tìm kiếm và lọc khoản chi

Yêu cầu phi chức năng đặt mục tiêu chịu được 500 khoản chi trong một nhóm. Ở quy mô đó, một danh sách cuộn đơn thuần không còn dùng được — người dùng cần tìm lại "bữa ăn hôm đi Đà Lạt" giữa hàng trăm dòng.

Bộ lọc hỗ trợ: khoảng thời gian, danh mục, người đã trả, thành viên phải chịu, trạng thái (`ACTIVE` / `LOCKED`), và tìm theo từ khóa trong mô tả. Các điều kiện lọc **kết hợp được với nhau**, và màn hình luôn hiển thị tổng số tiền của tập kết quả đang lọc — đây chính là thao tác "tổng hợp thủ công" mà đề tài muốn xóa bỏ.

Danh sách phân trang theo con trỏ (cursor) thay vì theo số trang, để không bị lặp hoặc sót bản ghi khi có khoản chi mới được thêm trong lúc người dùng đang cuộn.

**Trên ứng dụng di động, tìm kiếm và lọc chạy trên kho cục bộ** (Mục 7.14), nên dùng được cả khi ngoại tuyến. Bộ lọc tại máy giữ đúng ngữ nghĩa của API: các điều kiện khác nhau kết hợp bằng AND, nhiều giá trị trong cùng một điều kiện là OR, luôn loại khoản chi đã xóa, từ khóa không phân biệt dấu và hoa thường. Tổng số tiền của tập kết quả được cộng tại máy bằng `BigInt` trên đúng tập đang hiển thị, nên danh sách và tổng luôn khớp nhau. API tìm kiếm ở máy chủ vẫn giữ cho việc xuất bảng kê (Mục 7.13).

### 7.12 Chuyển quyền chủ nhóm và rời nhóm

Quy tắc "không thể rời nhóm khi số dư khác 0" tạo ra một ngõ cụt nếu không xử lý riêng vai trò chủ nhóm: chủ nhóm đã cân bằng công nợ và muốn rời đi sẽ khiến nhóm mất chủ vĩnh viễn — không ai mời được thành viên mới, không ai tạo được chi tiêu định kỳ, không ai lưu trữ được nhóm.

Do đó:

- Chủ nhóm **chuyển quyền** cho một thành viên đang hoạt động khác bất kỳ lúc nào. Sau khi chuyển, người cũ trở thành `MEMBER` thường.
- Chủ nhóm **không được rời nhóm khi chưa chuyển quyền**, kể cả khi số dư đã bằng 0.
- Nhóm chỉ có một thành viên duy nhất (chính là chủ nhóm) thì được rời và nhóm tự chuyển sang trạng thái lưu trữ.
- Mọi lần chuyển quyền đều ghi vào nhật ký nhóm và thông báo cho cả nhóm.

### 7.13 Lưu trữ nhóm và xuất bảng kê

**Lưu trữ.** Nhóm ngắn hạn (một chuyến du lịch) khác nhóm dài hạn (ở trọ chung): tới lúc nào đó nó *kết thúc*. Chủ nhóm có thể **lưu trữ** nhóm khi mọi số dư đã bằng 0. Nhóm đã lưu trữ chuyển sang chỉ-đọc: không thêm được khoản chi mới, nhưng vẫn xem được toàn bộ lịch sử. Chủ nhóm có thể **bỏ lưu trữ** bất kỳ lúc nào để đưa nhóm về hoạt động, ví dụ khi phát sinh chi phí muộn.

**Xuất bảng kê.** Xuất danh sách khoản chi và bảng số dư ra tệp **CSV** (để mở bằng Excel) và **PDF** (để chia sẻ trong nhóm chat). Bảng kê được **truy vấn trực tiếp** từ khoản chi và thanh toán tại thời điểm xuất, theo đúng bộ lọc đang áp dụng ở Mục 7.11 — không cần một bản tổng kết lưu sẵn, vì nhóm đã lưu trữ vốn chỉ-đọc nên truy vấn lại lúc nào cũng cho cùng kết quả. Nhờ vậy xuất được cả bảng kê một chuyến đi lẫn bảng kê cả năm, cho cả nhóm đang hoạt động lẫn đã lưu trữ.

### 7.14 Hoạt động khi mất kết nối

Đây là yêu cầu đặc thù của ứng dụng di động và là **điểm nhấn kỹ thuật phía mobile** của đồ án. Bối cảnh sử dụng của đề tài — quán ăn, điểm du lịch, chợ — trùng với những nơi sóng yếu nhất, đúng vào lúc người dùng cần ghi khoản chi nhất. Một ứng dụng bắt buộc phải có mạng mới nhập được khoản chi sẽ bị bỏ dùng ngay lần đầu gặp sự cố.

**Yêu cầu:**

1. Xem được dữ liệu đã tải trước đó khi không có mạng: danh sách nhóm, khoản chi, số dư gần nhất.
2. **Tạo được khoản chi mới khi không có mạng.** Khoản chi hiển thị ngay với dấu hiệu "chờ đồng bộ".
3. Tự động đồng bộ lên máy chủ khi có mạng trở lại, không cần người dùng thao tác gì thêm.
4. Người dùng luôn nhìn thấy rõ dữ liệu nào đã đồng bộ và dữ liệu nào còn đang chờ.
5. Thao tác chờ đồng bộ **không được gửi trùng** khi ứng dụng bị đóng và mở lại giữa chừng.

**Yêu cầu bắt buộc về tính đúng đắn:** số dư hiển thị lúc ngoại tuyến là **giá trị tạm tính tại thiết bị**, và giao diện phải nói rõ điều đó. Máy chủ vẫn là nguồn sự thật duy nhất.

Cụ thể, ứng dụng **luôn tự tính** số dư, tổng chi tiêu và tổng tiền kết quả lọc từ kho cục bộ bằng đúng công thức ở Mục 6.1 — cả khi có mạng — để danh sách và số liệu không bao giờ lệch nhau. Có mạng và vừa đồng bộ xong thì con số này chính là con số của máy chủ tại mốc `revision` đã kéo về. Nhãn "số liệu tạm tính, chưa đồng bộ" hiện khi thiết bị đang ngoại tuyến **hoặc** lượt đồng bộ gần nhất của nhóm thất bại. Để lỗi đồng bộ không thể làm sai tiền một cách im lặng, **mỗi lần mở nhóm khi có mạng**, ứng dụng so số dư tự tính với số dư máy chủ trả về; lệch thì xóa bản sao của nhóm đó, kéo lại từ đầu và ghi log. Tuyệt đối không cho phép **tạo thanh toán** khi đang ngoại tuyến — thanh toán phụ thuộc vào số dư của cả nhóm tại thời điểm thực, mà thiết bị ngoại tuyến không thể biết người khác vừa làm gì.

Cùng lý do đó, **mọi thao tác quản lý nhóm cũng bị cấm khi ngoại tuyến**, không được đưa vào hàng đợi chờ đồng bộ: **mời thành viên, xóa thành viên, rời nhóm, lưu trữ nhóm, bỏ lưu trữ nhóm, và chuyển quyền chủ nhóm**. Tất cả đều bị khóa bởi điều kiện phụ thuộc trạng thái *toàn nhóm* tại thời điểm thực (số dư của một hoặc nhiều thành viên khác, hoặc việc nhóm có đang có chủ hay không) — điều mà một thiết bị ngoại tuyến không có cách nào biết chắc. Ví dụ: A thấy số dư mình bằng 0 nên bấm rời nhóm lúc mất mạng; cùng lúc đó B (đang có mạng) tạo một khoản chi mới chia cho A, khiến số dư thật của A đã khác 0 trước khi thao tác rời của A kịp gửi lên — nếu cho phép rời ngoại tuyến, A sẽ trốn được nghĩa vụ vừa phát sinh. Nút/hành động tương ứng bị vô hiệu hoặc báo cần có mạng khi thiết bị đang ngoại tuyến, thay vì xếp vào hàng đợi.

**Lưu trữ cục bộ (đã chốt).** Local storage trên thiết bị (qua `Hive`, cụ thể là gói `hive_ce` — bản fork cộng đồng giữ nguyên API Hive v2, vì gói `hive` gốc đã ngừng bảo trì từ 06/2022), lưu bản sao dữ liệu đã tải và hàng đợi thao tác chờ đồng bộ. Bản sao gồm danh sách nhóm, chi tiết nhóm, **toàn bộ** khoản chi và thanh toán của mỗi nhóm đã mở, chỉ giữ các trường cần dùng.

**Local-first (đã chốt).** Mọi màn hình đọc từ kho cục bộ, có mạng hay không cũng vậy; một bộ đồng bộ chạy nền kéo thay đổi về kho và màn hình tự cập nhật theo kho. Màn hình hiện dữ liệu ngay, không chờ request, và trực tuyến lẫn ngoại tuyến đi chung một luồng đọc.

**Mô hình đồng bộ (đã chốt).** Tách riêng chiều đọc và chiều ghi:

- **Ghi (thao tác của chính người dùng):** hàng đợi thao tác cục bộ, gửi lại **theo đúng thứ tự tạo ra** khi có mạng trở lại — không đồng bộ theo mốc thời gian thay đổi, vì cách xử lý xung đột ở trên (xóa luôn thắng, LWW theo timestamp đã hiệu chỉnh) cần biết thứ tự và loại của từng thao tác, thứ mà mô hình theo mốc thời gian không giữ được rõ ràng.
- **Đọc (dữ liệu do người khác thay đổi):** **pull**, không dùng kênh đẩy (push/WebSocket) — bài toán này là xem số liệu khi mở app, không phải trò chuyện thời gian thực, nên không cần thêm hạ tầng ngoài REST API + hàng đợi đã chọn ở QĐ-6. Pull lại xảy ra khi: mở màn hình / app quay lại foreground; ngay sau khi tự mình ghi một khoản chi; định kỳ mỗi **30 giây** trong lúc tab Khoản chi hoặc tab Số dư đang hiện ở foreground (dừng khi rời tab hoặc xuống nền, để không tốn pin và dữ liệu di động); và khi mạng vừa có lại.

  Mỗi lần pull chỉ kéo **phần đã thay đổi**: `GET /groups/:id/changes?since=<revision đã lưu>` trả về các khoản chi và thanh toán có `revision` lớn hơn — kể cả khoản chi đã xóa, để thiết bị xóa nó khỏi kho — cùng `revision` mới để lưu cho lần sau. Không dùng `updated_at` làm mốc: Postgres gắn `now()` theo thời điểm transaction *bắt đầu*, nên một thay đổi bắt đầu sớm nhưng commit muộn sẽ mang mốc nhỏ hơn mốc thiết bị đã lưu và bị bỏ sót vĩnh viễn. `revision` được cấp trong lúc dòng nhóm bị khóa tới khi commit nên luôn tăng đúng thứ tự commit.

**Sơ đồ luồng đồng bộ.**

```mermaid
flowchart TD
    subgraph GHI["Ghi — hàng đợi thao tác cục bộ"]
        A["Người dùng thao tác<br/>khi ngoại tuyến"] --> B["Ghi vào hàng đợi cục bộ<br/>kèm version thấy lúc đó +<br/>timestamp đã hiệu chỉnh offset"]
        B --> C{"Có mạng trở lại?"}
        C -- Chưa --> C
        C -- Có --> D["Worker gửi thao tác<br/>theo đúng thứ tự hàng đợi"]
        D --> E{"CAS khớp version?"}
        E -- Khớp --> F["Ghi thành công, version + 1<br/>Xóa khỏi hàng đợi, đánh dấu đã đồng bộ"]
        E -- Lệch --> G["Lấy trạng thái mới nhất từ server"]
        G --> H{"Trạng thái hiện tại?"}
        H -- DELETED --> I{"Thao tác đang chờ là gì?"}
        I -- Update --> J["Bỏ thao tác<br/>Ghi nhật ký: không áp dụng vì đã xóa"]
        I -- Delete --> K["Coi như đã xong, bỏ qua"]
        H -- LOCKED --> L{"Đụng trường ảnh hưởng<br/>số dư, hoặc là xóa?"}
        L -- Có --> M["Từ chối hẳn, báo người dùng<br/>(Mục 7.4)"]
        L -- "Không, chỉ mô tả/danh mục/ảnh" --> D
        H -- ACTIVE --> N["So thời điểm thao tác thực<br/>(đã hiệu chỉnh offset)<br/>với updated_at trên server"]
        N --> O{"Thao tác cục bộ mới hơn?"}
        O -- Có --> D
        O -- Không --> P["Bỏ thao tác<br/>Ghi nhật ký: bị thay thế bởi bản mới hơn"]
    end

    subgraph DOC["Đọc — pull"]
        Q["Mở màn hình / app resume"] --> R["GET /groups/:id/changes<br/>?since=revision đã lưu"]
        S["Vừa tự ghi một khoản chi thành công"] --> R
        T["Định kỳ 30s khi tab Khoản chi<br/>hoặc tab Số dư đang hiện"] --> R
        V["Mạng vừa có lại"] --> R
        R --> U["Cập nhật kho local storage cục bộ<br/>(xóa khoản đã DELETED, upsert phần còn lại)<br/>lưu revision mới"]
        U --> W["Màn hình đọc kho,<br/>tự tính số dư và tổng"]
    end
```

**Số dư khi tạo thanh toán luôn mới nhất, không dùng bản đã pull định kỳ.** Vì tạo thanh toán bắt buộc phải có mạng (QT-22), màn hình tạo thanh toán **chạy một lượt đồng bộ ngay khi mở**, rồi mới tự tính số dư để gợi ý số tiền, thay vì dùng số đã pull định kỳ trước đó. Trường hợp số dư giảm giữa lúc mở màn hình và lúc bấm xác nhận (ví dụ người kia vừa trả bớt) đã được QT-17 chặn sẵn ("kiểm tại lúc tạo"): thao tác bị từ chối, người dùng phải tạo lại theo số dư mới. Trường hợp số dư tăng lên không cần xử lý gì thêm — thanh toán thấp hơn số dư mới vẫn là thanh toán một phần hợp lệ, và số dư còn lại tự hiện đúng ở lần pull kế tiếp.

**Trạng thái triển khai của hàng đợi (G3-7).** Hàng đợi hiện **chỉ nhận thao tác tạo khoản chi**; mỗi mục mang trường loại thao tác để thêm loại khác về sau mà không phải chuyển đổi dữ liệu. Sửa và xóa khoản chi **đã đồng bộ** vẫn bắt buộc có mạng; chỉ khoản chi **chưa đồng bộ** (còn trong hàng đợi) mới sửa hoặc xóa được khi ngoại tuyến — máy chủ chưa biết nó nên không ai dựa vào nó được. Đưa sửa/xóa vào hàng đợi, cùng với việc phân xử xung đột Mức 2 ngay dưới đây, thuộc gói G3-8 (thiết kế `2026-11-11-g3-8-xung-dot-dong-bo-design.md`): sau G3-8, sửa và xóa khoản chi đã đồng bộ cũng đi qua hàng đợi, mỗi khoản chi tối đa một thao tác chờ, và `PATCH`/`DELETE` nhận `Idempotency-Key` như tạo khoản chi. Mọi thao tác ghi đều **vào hàng đợi trước rồi mới gửi**, kể cả khi đang có mạng, nên trực tuyến và ngoại tuyến đi chung một đường và màn hình đóng ngay không chờ máy chủ.

Lỗi khi gửi chia hai loại. **Tạm thời** (mất mạng, timeout, 5xx, 429, phiên hết hạn): mục ở lại hàng đợi, thử lại theo đợt 30 giây → 1 phút → 2 phút → 5 phút, không giới hạn số lần. **Nghiệp vụ** (4xx còn lại): mục chuyển sang **hàng đợi chết** kèm mã lỗi và đề xuất xử lý — *Gửi lại*, *Sửa và gửi lại*, hoặc *Bỏ* — và không chặn các mục sau. Không có đường nào tự động bỏ một thao tác. Mục trong hàng đợi chết vẫn hiện trong danh sách nhưng **không** được cộng vào số dư, tổng chi tiêu hay tổng tiền kết quả lọc (máy chủ đã từ chối, đó không phải dữ liệu thật); mục đang chờ gửi thì được cộng và làm nhãn tạm tính bật lên.

Giới hạn đã biết của bản hiện tại: **không đồng bộ khi ứng dụng đã tắt hẳn** (thao tác được gửi khi mở lại app, khi app quay lại foreground, hoặc khi có mạng trở lại — đủ cho yêu cầu số 3); hàng đợi chỉ nằm trên máy, không có bản sao trên máy chủ; mỗi mục thuộc về một tài khoản và **sống qua đăng xuất**, tài khoản khác đăng nhập thì mục của người trước chỉ bị ẩn chứ không bị xóa; ngoại tuyến không đính kèm được ảnh hóa đơn (thêm sau khi đồng bộ); nhật ký nhóm xem ngoại tuyến chỉ có 20 dòng mới nhất.

**Xử lý xung đột (đã chốt).** Xung đột ngoại tuyến rơi vào hai mức, xử lý khác nhau.

**Mức 1 — trạng thái khoản chi đã đổi (`LOCKED`).** Nếu trong lúc thiết bị mất mạng nhóm phát sinh thanh toán, khoản chi chuyển sang `LOCKED`: thao tác chờ đồng bộ sửa **số tiền, kiểu chia, người trả, danh sách người chịu** hoặc **xóa** bị từ chối hẳn; thao tác sửa **mô tả, danh mục, ảnh** vẫn đồng bộ thành công. Quy tắc này lấy nguyên từ Mục 7.4, không có gì mới ở đây.

**Mức 2 — cùng một người sửa từ nhiều thiết bị** (điện thoại mất mạng, đồng thời sửa trên web, hoặc máy cũ còn đăng nhập), khoản chi vẫn `ACTIVE`. `version` chỉ dùng để ghi an toàn bằng khóa lạc quan khi gửi lên (giữ nguyên Mục 7.4: `WHERE id = ? AND version = ?`), **không** dùng để phân xử ai thắng — vì hai thao tác ngoại tuyến trên hai máy đều xuất phát từ cùng một version lúc mất mạng, nên version sau xung đột chỉ phản ánh máy nào có mạng lại trước, không phản ánh máy nào **sửa sau theo thời gian thực**. Ai thắng được quyết định bởi hai quy tắc:

- **Một bên là xóa → xóa luôn thắng vô điều kiện**, không so thời gian. Khớp với vòng đời khoản chi (Mục 7.3): `DELETED` là trạng thái cuối, không có cạnh nào quay lại `ACTIVE`, nên một thao tác sửa — dù mới hơn — cũng không được phép làm bản ghi đã xóa "sống lại".
- **Cả hai bên đều là sửa → so thời điểm thao tác thực tế**, bên sau thắng. Thời điểm này không lấy thẳng từ đồng hồ máy (dễ lệch giờ giữa các thiết bị), mà được hiệu chỉnh theo giờ máy chủ: mỗi lần gọi API thành công lúc còn mạng, ứng dụng tính `offset = giờ máy chủ − giờ máy` (từ header `Date` có sẵn, không cần API riêng) và lưu lại; timestamp gắn vào một thao tác trong hàng đợi khi offline là `giờ máy + offset` đã lưu gần nhất. Máy chưa từng gọi API nào trước khi offline dùng offset = 0.

Thao tác bị loại (thua ở một trong hai quy tắc trên) **không được âm thầm biến mất khỏi hàng đợi** — phải ghi một dòng vào nhật ký khoản chi ("một thay đổi ngoại tuyến từ thiết bị khác không được áp dụng vì đã có bản mới hơn"), giữ đúng lý do ban đầu của khóa lạc quan (Mục 7.4): âm thầm ghi đè dữ liệu tài chính là mất tiền im lặng, kể cả khi người ghi đè và người bị đè là cùng một người.

**Ca không quy tắc nào tự quyết được — xử lý kiểu git (G3-8).** Khoản chi đã `LOCKED` mà thao tác chờ đụng số tiền/kiểu chia/người trả/người chịu/ngày hoặc là xóa, và thao tác bị máy chủ từ chối vì lỗi nghiệp vụ (người chịu hoặc người trả đã rời nhóm, nhóm bị lưu trữ, …) đều chuyển sang trạng thái **xung đột**: máy giữ cả bản của mình lẫn ảnh chụp bản máy chủ, hiện hai bản cạnh nhau, và người dùng chọn **Giữ bản máy chủ** (ghi nhật ký), **Gộp tay** (sửa bản gộp rồi gửi lại trên nền `version` mới của máy chủ — máy chủ kiểm tra lại từ đầu, lệch nữa thì sinh xung đột mới), hoặc **Gửi lại** khi lý do từ chối có thể đã hết. Khoản đang xung đột được tính theo bản máy chủ. Không có đường nào tự áp một phần thay đổi.

### 7.15 Tổng nợ với bạn bè

Màn danh sách bạn bè hiện thêm, cạnh mỗi người bạn, **tổng số tiền người đó cần trả mình (hoặc mình cần trả người đó)**, cộng dồn qua mọi nhóm chung (cả nhóm thường lẫn nhóm ẩn của tab "Chi riêng"), kèm nút "Nhắc nợ".

**Sửa 2026-11-19: tính theo gợi ý thanh toán, không cộng song phương.** Bản đầu của mục này cộng trực tiếp từng khoản chi giữa hai người. Cách đó để lại **nợ ảo**: tôi trả hộ A 100, C trả hộ tôi 100, gợi ý thanh toán bảo "A trả thẳng C 100" (Mục 6.5). Trả xong thì số dư cả nhóm về 0, nhưng màn bạn bè vẫn hiện "A nợ tôi 100" và "tôi nợ C 100", và còn cho nhắc nợ khoản đó. Chi tiết và số đo nằm ở [spec nhóm ẩn, Mục 7.6–7.7](2026-11-18-nhom-an-no-ca-nhan-design.md).

**Đúng QĐ-2:** số dư ròng của từng nhóm là nguồn sự thật, nên số trên màn bạn bè **chính là số app bảo trả** (cùng một thuật toán với màn kế hoạch thanh toán và tab "Chi riêng"), không phải một cách tính riêng.

**Công thức**, với `tôi` và một người bạn `X`, cộng qua **mọi nhóm cả hai cùng có mặt** (`BalancesService.computeFriendDebts`):

```
net(tôi, X) = Σ_g [ Σ số tiền các dòng gợi ý "X trả tôi" trong nhóm g
                  − Σ số tiền các dòng gợi ý "tôi trả X" trong nhóm g ]
```

Gợi ý của nhóm g tính từ số dư nhóm (Mục 6.1, 6.5). Nhóm mà số dư của tôi bằng 0 thì không có dòng gợi ý nào dính tới tôi. Nhóm đã lưu trữ có mọi số dư bằng 0 (QT-09), nên chỉ góp mặt trong `sharedGroups`. Ở nhóm từ 3 người trở lên, nợ có thể "chuyển chủ" khi có khoản mới (thuật toán tối ưu lại ai trả ai); đây là hệ quả chấp nhận của QĐ-2.

Dương = X đang nợ tôi ("CẦN NHẬN"); âm = tôi đang nợ X ("CẦN TRẢ"). Chỉ tính `SETTLEMENT` đã `COMPLETED` — nhất quán với cách số dư nhóm chỉ đổi khi giao dịch đã xác nhận thật (Mục 6.1); thanh toán còn `PENDING`/`AWAITING_CONFIRMATION` chưa chắc xảy ra nên không được trừ. Không lưu kết quả này ở đâu cả — tính lại mỗi lần gọi API, đúng nguyên tắc "số dư không được lưu trữ" ở Mục 6.1.

**API riêng, không đụng `GET /friends` hiện có.** `GET /friends` phục vụ các luồng chọn bạn bè (thêm vào nhóm...), không hiển thị tiền, giữ nguyên không phân trang. Thêm endpoint mới `GET /friends/debt-summary?cursor=&limit=20`, sắp theo `friendId` (khóa duy nhất, ổn định) chứ không theo `netAmount` — cursor phân trang cần một cột duy nhất để đảm bảo không lặp/không sót bản ghi (Mục 7.11); `netAmount` không duy nhất nên không dùng làm khóa sắp xếp. Số dư mỗi nhóm lấy bằng câu `getBalances` sẵn có (mỗi nhóm một câu, chạy song song); thuật toán gợi ý và phép cộng theo người chạy ở tầng service bằng `BigInt`, đúng QT-24. Trả về mỗi trang danh sách `{ friendId, netAmount, sharedGroups: [{id, name}], remindedToday }`. Người có `netAmount = 0` không xuất hiện trong danh sách này. Nút "Nhắc nợ" chỉ hiện khi `netAmount > 0` (mình là chủ nợ). `remindedToday` cho nút nhớ trạng thái "đã nhắc hôm nay" khi mở lại màn.

**Nhắc nợ.** Tái dùng cơ chế ở QT-15, giới hạn 1 lần/ngày cho mỗi cặp tài khoản chủ nợ–người nợ, kể cả khi hai người có nhiều nhóm chung. `POST /friends/:userId/remind-debt` chỉ chấp nhận bạn hiện tại đang có `netAmount > 0`, ghi hạn mức vào bảng `personal_debt_reminders` hiện có rồi gọi notification dispatcher sau commit; không tạo bảng hay cơ chế giới hạn tần suất riêng.

**Hiện trạng (2026-11-19): đã triển khai** backend (`FriendDebtService`, dùng chung `BalancesService.computeFriendDebts` với tab "Chi riêng" — trước gọi là "Sổ nợ") và giao diện (màn bạn bè).

---

## 8. Kiến trúc hệ thống

```mermaid
flowchart TB
    subgraph Client["Thiết bị người dùng"]
        APP["Ứng dụng Flutter<br/>(Android / iOS)"]
    end

    subgraph Backend["Backend — NestJS modular monolith"]
        API["REST API<br/>auth · users · friendships · groups · labels<br/>expenses · settlements · payments<br/>notifications · ledger · statistics · admin"]
        WORKER["Notification Worker<br/>push · email · scheduler định kỳ"]
    end

    subgraph Data["Tầng dữ liệu"]
        PG[("PostgreSQL<br/>nguồn sự thật")]
        REDIS[("Redis<br/>cache · thu hồi token · hàng đợi BullMQ")]
        OBJ[("Object Storage<br/>ảnh hóa đơn")]
    end

    subgraph External["Dịch vụ ngoài"]
        GOOGLE["Google OAuth"]
        FCM["Firebase Cloud Messaging"]
        SMTP["SMTP Email"]
        BANK["Ngân hàng thật / NAPAS<br/>(chỉ nhận chuyển khoản VietQR)"]
    end

    subgraph Device["Trên máy Android của người dùng"]
        LISTEN["Dịch vụ lắng nghe Kotlin<br/>NotificationListenerService"]
    end

    APP -->|HTTPS / REST| API
    APP -->|đăng nhập| GOOGLE
    API --> PG
    API --> REDIS
    API --> OBJ
    API -->|đẩy job| REDIS
    REDIS -->|nhận job| WORKER
    WORKER --> FCM
    WORKER --> SMTP
    WORKER --> PG
    API -->|sinh chuỗi VietQR, không gọi API ngân hàng| BANK
    BANK -->|thông báo biến động số dư| LISTEN
    LISTEN -->|sự kiện có ký HMAC| API
    FCM -->|thông báo đẩy| APP
```

**Hiện trạng hạ tầng (2026-11-16) — khác sơ đồ trên ở bốn điểm:**

| Sơ đồ | Mã nguồn hiện tại | Lý do / hệ quả |
| --- | --- | --- |
| Redis cho cache, thu hồi token, hàng đợi BullMQ | **Chưa dùng Redis.** Refresh token lưu bảng PostgreSQL; số dư tính lại mỗi lần (cộng bằng SQL trên `decimal`, không cache); bộ đếm giới hạn đăng nhập nằm trong bộ nhớ | Ít thành phần hơn để vận hành. Chạy nhiều instance thì bộ đếm đăng nhập phải chuyển ra kho chung |
| Notification Worker riêng nhận job từ Redis | Việc nền chạy **trong cùng tiến trình API** bằng `@nestjs/schedule`: phát thông báo (30 giây), lịch định kỳ (mỗi phút), thông báo hẹn giờ (mỗi phút). Hàng đợi thông báo là bảng PostgreSQL, ghi ngay sau commit nghiệp vụ | Dòng đã xếp hàng không mất khi tiến trình chết — lượt quét sau xử lý tiếp |
| SMTP Email | **Không có email** | Chỉ FCM + hộp thư trong ứng dụng |
| Object Storage | **Cloudinary** cho ảnh đại diện, ảnh hóa đơn, logo | — |

Ngoài ra: log có cấu trúc qua Winston, tùy chọn đẩy log từ mức cảnh báo lên **Better Stack** khi chạy production (`BETTER_STACK_SOURCE_TOKEN`); triển khai trên Render.

Mũi tên từ API sang ngân hàng là **một chiều và không phải lời gọi mạng** — hệ thống chỉ dựng chuỗi VietQR theo chuẩn công khai. Tiền đi thẳng từ app ngân hàng của người trả tới ngân hàng, không qua hệ thống. Đường duy nhất tiền "quay lại" hệ thống là **thông báo hiện trên máy người nhận**.

### 8.1 Nguyên tắc phân module

Mỗi module là một thư mục độc lập với controller, service và entity riêng. Module giao tiếp với nhau **qua service interface được công khai**, tuyệt đối không truy vấn trực tiếp vào bảng của module khác. Nguyên tắc này giữ cho ranh giới rõ ràng và cho phép tách thành service riêng về sau nếu cần, đồng thời cho phép 5 người làm song song mà không dẫm chân nhau.

Module `expenses` và `settlements` là lõi tài chính, phụ thuộc lẫn nhau chặt chẽ, nên do **cùng một người** phụ trách.

### 8.2 Cổng lắng nghe thông báo ngân hàng

*Thay cho Mock Payment Gateway ở bản trước (QĐ-5 sửa đổi). Đặc tả đầy đủ: [spec cổng lắng nghe](2026-10-16-cong-lang-nghe-thong-bao-ngan-hang-design.md).*

**Không còn service riêng.** Vai trò "ngân hàng" do ngân hàng thật đảm nhiệm; phần việc của hệ thống chia làm ba mảnh:

| Thành phần | Nằm ở đâu | Việc |
| --- | --- | --- |
| Sinh VietQR | Module `payments` trong API chính | Dựng chuỗi EMVCo chuẩn Napas quét được bằng app ngân hàng thật, gắn mã tham chiếu `BTL`+6 ký tự vào nội dung chuyển khoản. Quản lý vòng đời intent: hết hạn 15 phút, thu hồi khi tạo mã mới |
| Dịch vụ lắng nghe | **Kotlin** trên máy Android, `NotificationListenerService` | Đọc thông báo ngân hàng, lọc theo `BANK_RULE`, ký HMAC rồi gửi về máy chủ. Có hàng đợi riêng khi mất mạng, trần 10 lần thử lại. Secret thiết bị và hàng đợi được niêm phong AES-GCM bằng khoá Android Keystore |
| Tiếp nhận và đối soát | Module `payments` trong API chính | Ba lớp phòng vệ, parse theo `BANK_RULE`, đối soát trong **một transaction** có `SELECT ... FOR UPDATE` |

**Vì sao phần lắng nghe viết bằng Kotlin chứ không phải Dart.** Nếu phải qua Flutter engine, sự kiện chỉ gửi được khi ứng dụng còn sống — người dùng vuốt tắt app là mất. Kotlin tự ký HMAC bằng khóa thiết bị (`LISTENER_DEVICE`) và tự gửi, nên **không cần phiên đăng nhập và không cần Dart chạy**. Android tự khởi động lại tiến trình để bind listener, nên tắt app vẫn ghi nhận được.

**Ba lớp phòng vệ giữ nguyên giá trị kỹ thuật của bản trước**, chỉ đổi nguồn phát:

1. **Chữ ký HMAC-SHA256**, so sánh bằng `timingSafeEqual`. Phần được ký là `X-Timestamp + "." + thân yêu cầu` — dấu thời gian nằm **trong** vùng ký, nên kẻ gian không thể lấy một yêu cầu cũ rồi sửa dấu thời gian cho mới.
2. **Dấu thời gian** lệch quá 5 phút thì từ chối.
3. **Khóa chống trùng** là `UNIQUE` ở tầng cơ sở dữ liệu trên `SHA256(gói + nội dung + thời điểm)`. Trùng khóa mà `processed_at` còn NULL thì **vẫn xử lý lại** — trùng khóa không đồng nghĩa đã xử lý xong, và bỏ qua nhầm chỗ này sẽ làm **mất giao dịch trong im lặng**.

**Thu hồi theo thiết bị.** Mất điện thoại thì thu hồi `LISTENER_DEVICE` của máy đó; quyền gửi sự kiện tắt ngay, độc lập với việc đăng xuất.

**Trạng thái triển khai (2026-10-28).** Backend theo [plan 2026-10-27](../plans/2026-10-27-cong-lang-nghe-backend.md), mobile theo [plan 2026-10-28](../plans/2026-10-28-cong-lang-nghe-mobile.md) — đã có mã và test tự động, chưa chạy [kịch bản kiểm thử trên máy thật](../plans/2026-10-28-cong-lang-nghe-kich-ban-test.md). Những chỗ mã làm khác thiết kế ban đầu (ví dụ dùng thẳng Android Keystore thay `EncryptedSharedPreferences` đã bị Google ngừng hỗ trợ) ghi ở Mục 11 của [spec cổng lắng nghe](2026-10-16-cong-lang-nghe-thong-bao-ngan-hang-design.md).

---

## 9. Các luồng nghiệp vụ chính

### 9.1 Thêm khoản chi

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant A as Flutter App
    participant API as NestJS API
    participant DB as PostgreSQL
    participant Q as Redis Queue
    participant W as Worker

    U->>A: Nhập khoản chi + chọn kiểu chia
    A->>A: Tính trước phần chia, hiển thị xem trước
    A->>API: POST /groups/:id/expenses
    API->>API: Xác thực tổng phần chia bằng số tiền
    alt Không hợp lệ
        API-->>A: 400 — trả lỗi chi tiết từng dòng
    else Hợp lệ
        API->>DB: BEGIN TRANSACTION
        API->>DB: Ghi EXPENSE
        API->>DB: Ghi EXPENSE_SHARE (nhiều dòng)
        API->>DB: Ghi LEDGER_ENTRY
        API->>DB: COMMIT
        API->>Q: Đẩy job thông báo
        API-->>A: 201 — trả khoản chi và số dư mới
        A->>U: Hiển thị số dư nhóm đã cập nhật
        Q->>W: Nhận job
        W->>W: Gửi push và email cho thành viên liên quan
    end
```

Toàn bộ việc ghi dữ liệu nằm trong **một transaction**. Việc gửi thông báo nằm **ngoài** transaction và bất đồng bộ — thông báo lỗi không được phép làm hỏng việc ghi khoản chi.

### 9.2 Thanh toán trong hệ thống (VietQR thật & cổng lắng nghe)

```mermaid
sequenceDiagram
    participant A as Người nợ (A)
    participant APPA as App máy A
    participant BANK as Ngân hàng thật<br/>(NAPAS)
    participant KOT as Listener Kotlin<br/>máy B (người nhận)
    participant API as NestJS API
    participant DB as PostgreSQL

    A->>APPA: Chọn "Thanh toán trong hệ thống" (100.000đ cho B)
    APPA->>API: POST /settlements/:id/payment-intent
    API->>DB: Tạo SETTLEMENT (PENDING) + PAYMENT_INTENT<br/>ref_code duy nhất, expires_at = +15 phút
    API-->>APPA: Trả refCode, qrPayload (EMVCo), expiresAt
    APPA->>A: Vẽ mã QR + đếm ngược 15:00 + nút "Tạo mã mới"

    opt Mã hết hạn hoặc người dùng bấm "Tạo mã mới"
        APPA->>API: POST /settlements/:id/payment-intent?refresh=true
        API->>DB: Thu hồi intent cũ (revoked_at), sinh intent mới
        Note over DB: unique chỉ áp cho intent<br/>còn hiệu lực (revoked_at IS NULL)
    end

    A->>BANK: Quét mã bằng app ngân hàng, chuyển tiền THẬT
    Note over BANK: Hệ thống không nằm trên đường đi này —<br/>không gọi API ngân hàng, không giữ tiền

    BANK-->>KOT: Thông báo biến động số dư hiện trên máy B
    KOT->>KOT: Lọc theo BANK_RULE, trích số tiền + ref_code
    KOT->>KOT: Ký HMAC-SHA256 trên X-Timestamp + "." + body<br/>bằng khóa thiết bị (không cần phiên đăng nhập)
    KOT->>API: POST /payments/bank-notifications

    API->>API: Lớp 0 — thiết bị có trong LISTENER_DEVICE, chưa thu hồi?
    API->>API: Lớp 1 — chữ ký HMAC đúng? (timingSafeEqual)
    API->>API: Lớp 2 — dấu thời gian lệch dưới 5 phút?
    API->>API: Lớp 3 — khóa chống trùng đã xử lý xong chưa?

    alt Thiết bị lạ, chữ ký sai, hoặc dấu thời gian quá hạn
        API->>DB: Ghi WEBHOOK_EVENT làm bằng chứng (processed_at = NULL)
        API-->>KOT: 401 — từ chối
    else Đã xử lý xong trước đó
        API-->>KOT: 200 OK — bỏ qua, không ghi trùng
    else Hợp lệ và chưa xử lý xong
        API->>DB: BEGIN
        API->>DB: Tra PAYMENT_INTENT theo ref_code (kể cả mã đã thu hồi)
        API->>DB: SELECT settlement FOR UPDATE
        API->>DB: SETTLEMENT sang COMPLETED, ghi actual_amount
        API->>DB: EXPENSE ACTIVE sang LOCKED (QĐ-3)
        API->>DB: Ghi LEDGER_ENTRY + đánh dấu processed_at
        API->>DB: COMMIT
        API-->>KOT: 200 OK
    end
```

Ba lớp phòng vệ — chữ ký, dấu thời gian, khóa chống trùng — vẫn là **hạng mục có giá trị kỹ thuật cao nhất** của đồ án, và **ba kịch bản demo bắt buộc của bản trước còn nguyên**: chữ ký sai bị từ chối, sự kiện lặp lại không ghi trùng, sự kiện cũ bị coi là phát lại. Khác biệt là giờ tiền chuyển trong demo là **tiền thật**, nên ca "chuyển thiếu tiền" không còn là diễn.

**Người nhận chưa sẵn sàng nhận QR (2026-11-19).** Trước khi tạo dòng `SETTLEMENT` `PENDING` cho luồng QR, máy chủ kiểm người nhận đã có tài khoản nhận tiền và ngân hàng đó có trong danh sách VietQR; thiếu thì trả `PAYEE_PAYOUT_ACCOUNT_MISSING` / `UNSUPPORTED_BANK` và **không tạo dòng nào**. Trước đây dòng vẫn được tạo rồi màn QR mới báo lỗi, để lại dòng mồ côi chiếm chỗ "một thanh toán đang mở mỗi cặp" (QT-18) tới khi có người hủy tay. Cùng một hàm kiểm (`qrPayeeAccount`) dùng lại lúc sinh mã QR.

Hai điểm đáng nêu khi trình bày:

- **Không có điểm hỏng duy nhất.** Máy người nhận không nghe được thì trục tiền-ra trên máy người trả gánh; cả hai đều không nghe được thì rơi về đường xác nhận thủ công vốn đã có (ma trận hai trục, Mục 7.5). Mất mạng thì hàng đợi trong Kotlin giữ lại và ký lại với dấu thời gian mới khi gửi.
- **Mã QR không thể vô hiệu hóa thật.** Thu hồi intent chỉ tắt hiển thị và trạng thái chờ trong hệ thống; tiền về bằng mã cũ vẫn được đối soát (Mục 7.5).

### 9.3 Thanh toán ngoài hệ thống (Xác nhận 2 bước)

```mermaid
sequenceDiagram
    participant A as Người nợ (A)
    participant B as Người nhận / Chủ nợ (B)
    participant APP_A as Flutter App (A)
    participant APP_B as Flutter App (B)
    participant API as NestJS API
    participant DB as PostgreSQL

    A->>APP_A: Bấm "Tôi đã thanh toán ngoài hệ thống"
    APP_A->>API: POST /groups/:groupId/settlements/manual
    API->>DB: Ghi SETTLEMENT (MANUAL, status = AWAITING_CONFIRMATION)
    API->>DB: Ghi LEDGER_ENTRY (Tạo yêu cầu xác nhận)
    API-->>APP_A: 201 Created (Trạng thái: Chờ người nhận xác nhận)
    API->>APP_B: Thông báo đẩy/Email: "A báo đã trả 100.000đ cho bạn"

    B->>APP_B: Mở app, xem danh sách "Yêu cầu xác nhận"
    
    alt B bấm "Xác nhận đã nhận"
        B->>APP_B: Bấm "Xác nhận đã nhận"
        APP_B->>API: PATCH /groups/:groupId/settlements/:id/confirm (action = CONFIRM)
        API->>DB: Cập nhật SETTLEMENT sang COMPLETED (confirmed_at = now())
        API->>DB: Khóa các EXPENSE liên quan (ACTIVE sang LOCKED)
        API->>DB: Ghi LEDGER_ENTRY
        API-->>APP_B: 200 OK (Thanh toán hoàn tất)
        API->>APP_A: Thông báo: "B đã xác nhận khoản thanh toán"
    else B bấm "Từ chối"
        B->>APP_B: Bấm "Từ chối"
        APP_B->>API: PATCH /groups/:groupId/settlements/:id/confirm (action = REJECT)
        API->>DB: Cập nhật SETTLEMENT sang REJECTED
        API->>DB: Ghi LEDGER_ENTRY
        API-->>APP_B: 200 OK (Đã từ chối)
        API->>APP_A: Thông báo: "B từ chối xác nhận khoản thanh toán"
    end
```

---

## 10. Quy tắc nghiệp vụ

Các quy tắc dưới đây phải được thực thi ở **phía máy chủ**. Kiểm tra phía ứng dụng chỉ để cải thiện trải nghiệm, không được coi là ràng buộc.

| Mã | Quy tắc |
| --- | --- |
| QT-01 | Tổng các phần chia phải bằng đúng số tiền khoản chi |
| QT-02 | Tổng số dư của mọi thành viên trong một nhóm luôn bằng 0 |
| QT-03 | Mọi số tiền là số nguyên VND, không âm, lưu bằng kiểu `decimal` phần thập phân bằng 0 và truyền qua API dưới dạng chuỗi (Mục 6.6) |
| QT-04 | Phần dư khi chia không hết luôn dồn cho người đã trả tiền |
| QT-05 | Khoản chi ở trạng thái `LOCKED` không thể đổi số tiền, kiểu chia, người đã trả, người phải chịu, và không thể xóa, bằng bất kỳ đường nào |
| QT-06 | Chỉ **người tạo** khoản chi được sửa hoặc xóa khoản chi đó, và chỉ khi nó còn `ACTIVE`. Chủ nhóm không có quyền này |
| QT-07 | Không thể rời nhóm khi số dư của mình khác 0 |
| QT-08 | Không thể xóa thành viên khỏi nhóm khi số dư của họ khác 0 |
| QT-09 | Không thể xóa nhóm; chỉ lưu trữ, và chỉ khi mọi số dư đều bằng 0. Nhóm đã lưu trữ là chỉ-đọc; chủ nhóm bỏ lưu trữ được bất kỳ lúc nào |
| QT-10 | Nhật ký nhóm không có API sửa hoặc xóa, với mọi vai trò |
| QT-11 | Sự kiện ngân hàng thiếu chữ ký hợp lệ luôn bị từ chối. Phần được ký phải gồm cả dấu thời gian (`X-Timestamp + "." + thân yêu cầu`), so sánh bằng hàm chống rò rỉ thời gian |
| QT-12 | Sự kiện ngân hàng trùng khóa chống trùng chỉ được xử lý một lần. **Trùng khóa mà chưa xử lý xong (`processed_at` NULL) thì vẫn phải xử lý lại** — coi trùng khóa là đã xong sẽ làm mất giao dịch trong im lặng |
| QT-13 | Thanh toán luôn ghi nhận số tiền thực nhận vào `actual_amount`, không ghi đè `amount`; số dư dùng `COALESCE(actual_amount, amount)`. `actual_amount` chỉ được ghi một lần lúc chuyển sang `COMPLETED` |
| QT-14 | Đăng xuất phải thu hồi refresh token phía máy chủ |
| QT-15 | Nhắc nợ giới hạn một lần mỗi ngày cho mỗi cặp người. *Hiện thực:* nhắc tay theo cặp (chủ nợ, người nợ) bằng khóa chính `personal_debt_reminders`; lịch nhắc tự động theo (người nợ, nhóm, ngày) bằng `debt_reminder_sends` (Mục 7.5, 7.6) |
| QT-16 | Khoản chi `LOCKED` vẫn cho sửa mô tả, danh mục và ảnh hóa đơn; mọi lần sửa phải vào nhật ký |
| QT-17 | Thanh toán không được vượt quá `min(nợ ròng của người được yêu cầu, phần nhóm đang nợ người yêu cầu)`, kiểm tại lúc tạo |
| QT-18 | Mỗi cặp thành viên trong một nhóm chỉ có tối đa một yêu cầu thanh toán đang mở (`PENDING` hoặc `AWAITING_CONFIRMATION`) |
| QT-19 | Cập nhật khoản chi phải kèm số phiên bản đúng, sai phiên bản thì từ chối |
| QT-20 | Chủ nhóm không thể rời nhóm khi chưa chuyển quyền cho thành viên khác |
| QT-22 | Không thể tạo thanh toán khi thiết bị đang ngoại tuyến |
| QT-23 | Thao tác ngoại tuyến gửi lên phải kèm khóa chống trùng để không ghi hai lần |
| QT-24 | Mọi phép tính trên số tiền chỉ được thực hiện ở tầng service bằng `BigInt`; DTO phải từ chối số tiền có phần thập phân trước khi ghi, vì cột `decimal(20, 0)` sẽ làm tròn âm thầm |
| QT-25 | Mời thành viên, xóa thành viên, rời nhóm, lưu trữ nhóm, bỏ lưu trữ nhóm và chuyển quyền chủ nhóm đều yêu cầu thiết bị đang có mạng; không thao tác nào trong nhóm này được đưa vào hàng đợi ngoại tuyến |
| QT-26 | Sự kiện **tiền vào** chỉ được chấp nhận khi thiết bị gửi thuộc về đúng `payeeMemberId` của thanh toán đó. Không khớp thì từ chối và **ghi log cảnh báo** — đây là dấu hiệu gian lận duy nhất đáng theo dõi |
| QT-27 | Sự kiện **tiền ra** chỉ được chấp nhận khi thiết bị gửi thuộc về đúng `payerMemberId` của thanh toán đó |
| QT-28 | Sự kiện **tiền ra** không bao giờ được chuyển thanh toán sang `COMPLETED`; nhiều nhất là sang `AWAITING_CONFIRMATION`. Chỉ tiền **về tài khoản người nhận** mới là bằng chứng thanh toán hoàn tất |
| QT-29 | Mỗi thanh toán có **tối đa một** `PAYMENT_INTENT` còn hiệu lực tại một thời điểm, ràng buộc bằng unique một phần trên các dòng chưa thu hồi. Mã đã hết hạn hoặc đã thu hồi **vẫn phải tra ngược được** về đúng thanh toán, và tiền về bằng mã đó vẫn được đối soát |
| QT-30 | Chỉ **người trả** được tạo hoặc làm mới mã QR của một thanh toán, và chỉ khi thanh toán còn ở `PENDING` |

---

## 11. Yêu cầu phi chức năng

| Nhóm | Yêu cầu cụ thể |
| --- | --- |
| **Hiệu năng** | API đọc phản hồi dưới 500ms ở phân vị 95 với nhóm 20 thành viên và 500 khoản chi. Màn hình danh sách khoản chi phân trang. Tính số dư có bộ nhớ đệm Redis, vô hiệu khi có thay đổi. *Hiện trạng:* chưa cache — số dư cộng bằng SQL trên cột `decimal` (2026-11-13) thay vì tải mọi dòng chia; chưa đo P95 |
| **Bảo mật** | Toàn bộ giao tiếp qua HTTPS. Access token 15 phút, refresh token 7 ngày có xoay vòng và thu hồi. Đăng nhập giới hạn 10 lần/phút/IP. Kiểm tra quyền theo nhóm ở mọi endpoint. Sự kiện ngân hàng ký HMAC-SHA256 bằng khóa riêng từng thiết bị, thu hồi được theo máy. Không ghi thông tin nhạy cảm (token, số tài khoản, chữ ký HMAC, nội dung thông báo ngân hàng) vào log |
| **Tính sẵn sàng** | Lỗi thông báo hoặc lỗi cổng thanh toán không được làm hỏng chức năng lõi. Worker chết thì job vẫn nằm trong hàng đợi, xử lý lại khi worker sống lại |
| **Khả năng mở rộng** | Ranh giới module rõ ràng cho phép tách service khi cần. Tầng API không lưu trạng thái, nhân bản được |
| **Ghi log** | Log có cấu trúc dạng JSON kèm mã truy vết cho mỗi request. Ghi log riêng cho mọi thao tác tài chính và mọi sự kiện ngân hàng nhận được, **kể cả sự kiện bị từ chối** — bằng chứng cho ca giả mạo nằm ở đây |
| **Giám sát** | Endpoint kiểm tra sức khỏe cho API và worker. Theo dõi độ dài hàng đợi và số job thất bại. *Hiện trạng:* có `/health`; log tập trung trên Better Stack (tùy chọn) |
| **Trải nghiệm ngoại tuyến** | Ứng dụng mở được và xem được dữ liệu đã tải khi không có mạng. Khoản chi tạo lúc ngoại tuyến hiển thị ngay kèm dấu hiệu chờ đồng bộ, và tự gửi lên khi có mạng lại |

---

## 12. Lộ trình và phân công

```mermaid
gantt
    title Lộ trình dự án theo ngày
    dateFormat YYYY-MM-DD
    axisFormat %d/%m
    todayMarker off

    section Mốc 1 — Xương sống công nợ (21/9 – 4/10)
    Chốt mô hình dữ liệu chung      :m0, 2026-09-21, 2d
    Auth, nhóm, thành viên          :m1a, after m0, 3d
    Khoản chi và 4 kiểu chia        :m1b, after m1a, 4d
    Số dư và thuật toán netting     :m1c, after m1b, 2d
    Thanh toán thủ công, nhật ký    :m1d, after m1c, 2d

    section Mốc 2 — Xã hội và tổ chức (5/10 – 14/10)
    Kết bạn, QR, deep link          :m2a, 2026-10-05, 4d
    Nhãn nhóm và thống kê           :m2b, 2026-10-05, 5d
    Tìm kiếm, lọc, chuyển quyền     :m2c, after m2a, 4d

    section Mốc 3 — Điểm nhấn kỹ thuật (15/10 – 25/10)
    VietQR thật và payment intent   :m3a0, 2026-10-15, 3d
    Cổng lắng nghe, 3 lớp phòng vệ  :m3a, after m3a0, 5d
    Listener Kotlin trên Android    :m3a2, 2026-10-18, 5d
    Notification worker và queue    :m3b, 2026-10-15, 4d
    Hoạt động ngoại tuyến (mobile)  :m3d, 2026-10-15, 6d
    Chi tiêu định kỳ                :m3c, after m3a, 3d

    section Mốc 4 — Rà soát kỹ thuật, tài liệu (26/10 – 4/11)
    Rà soát kỹ thuật                :m4a, 2026-10-26, 4d
    Tài liệu hướng dẫn sử dụng      :m4b, 2026-10-26, 6d
    Test và demo                    :m4c, after m4a, 3d

    section Mốc 5 — Hoàn thiện (5/11 – trước thi 3 ngày)
    Lưu trữ nhóm, xuất CSV/PDF      :m5a, 2026-11-05, 7d
    Hoàn thiện sản phẩm             :m5b, after m5a, 7d
```

**Vị trí của các hạng mục bổ sung:**

- **Khóa lạc quan** thuộc Mốc 1, làm cùng module khoản chi. Nó thay đổi mô hình khoản chi nên phải có mặt từ đầu, không thể ghép vào sau.
- **Thanh toán qua cổng** làm cùng module thanh toán chứ không tách thành hạng mục riêng: nó chỉ là một `SETTLEMENT` `PENDING` do người trả tự khởi tạo, cộng một phép kiểm giới hạn ở tầng service.
- **Cổng lắng nghe có phần việc nằm ở cả hai phía**: sinh VietQR và ba lớp phòng vệ thuộc backend; dịch vụ lắng nghe Kotlin, màn công bố quyền và hàng đợi gửi thuộc mobile. Hai phần ghép với nhau qua đúng một hợp đồng HTTP, nên làm song song được.
- **Tìm kiếm, lọc và chuyển quyền chủ nhóm** thuộc Mốc 2 — đây là phần hoàn thiện trải nghiệm, không đụng tới lõi tài chính.
- **Hoạt động ngoại tuyến** thuộc Mốc 3 và chạy **song song** với công việc cổng lắng nghe của backend, do người mobile phụ trách. Nhờ tách đôi như vậy, hai điểm nhấn kỹ thuật của đồ án — một phía backend, một phía mobile — không tranh nhau thời gian.
- **Lưu trữ nhóm và xuất bảng kê** thuộc Mốc 5, là hạng mục cắt được nếu thiếu thời gian mà không ảnh hưởng phần còn lại.

**Phân công 5 người:**

| Vai | Phụ trách |
| --- | --- |
| **BE-1** (nhóm trưởng kỹ thuật) | `auth`, `users`, `friendships`, `groups`, `labels`, `admin` — và **chốt schema chung trong tuần 1** |
| **BE-2** (người vững nhất) | `expenses`, `settlements`, `ledger`, `statistics` — **lõi tài chính** |
| **BE-3** | `payments` (VietQR, `bank_rules`, `listener_devices`, ba lớp phòng vệ, đối soát) + `notifications` + worker + scheduler |
| **MB-1** | Ứng dụng: đăng nhập, nhóm, danh sách khoản chi, **màn hình chia tiền** (phức tạp nhất phía giao diện), tìm kiếm và lọc |
| **MB-2** | Ứng dụng: số dư và gợi ý thanh toán, màn QR thanh toán, **dịch vụ lắng nghe Kotlin** và màn công bố quyền, thống kê và biểu đồ, thông báo, QR và deep link, **hoạt động ngoại tuyến** |

> **Cảnh báo tải việc:** MB-2 đang gánh cả cổng lắng nghe lẫn hoạt động ngoại tuyến — hai điểm nhấn kỹ thuật nặng nhất phía mobile, cùng nằm ở Mốc 3. Nếu lịch căng thì chuyển phần lắng nghe Kotlin sang MB-1 hoặc BE-3, vì nó ghép với phần còn lại chỉ qua một hợp đồng HTTP.

**Hai quy tắc làm việc bắt buộc:**

1. **BE-1 chốt schema xong trong tuần 1**, và chỉ một người được merge migration. Đây là nguồn xung đột lớn nhất khi 5 người làm song song trên cùng cơ sở dữ liệu.
2. **Người viết lõi tài chính không viết kiểm thử cho chính mình.** BE-1 hoặc BE-3 viết test cho module `expenses`/`settlements`. Đây là nơi dễ sai nhất và cũng là nơi cần con mắt thứ hai nhất.

---

## 13. Chiến lược kiểm thử

Với một hệ thống tài chính, kiểm thử tự động vừa là biện pháp kỹ thuật vừa là **bằng chứng thuyết phục nhất khi bảo vệ đồ án**.

### Tầng 1 — Kiểm thử đơn vị cho lõi tính toán (~40 ca, ưu tiên cao nhất)

Rẻ để viết, giá trị cao nhất. Các ca bắt buộc:

- Chia đều 100.000 cho 3 người → `33.334 / 33.333 / 33.333`, tổng khớp tuyệt đối.
- Chia đều cho 1 người → toàn bộ số tiền.
- Chia theo phần trăm với tổng 99% → **báo lỗi**, không tự làm tròn.
- Chia theo số tiền cụ thể lệch tổng → **báo lỗi**.
- Gửi kiểu chia `SHARE` (đã bỏ) → báo lỗi `INVALID_SPLIT`.
- Netting với A→B→C như ví dụ đề bài → đúng **một** giao dịch A→C.
- Netting nhóm 6 người số dư lẫn lộn → số giao dịch **≤ n−1**.
- Netting khi mọi số dư bằng 0 → không sinh giao dịch nào.
- **Thực hiện hết mọi giao dịch do thuật toán gợi ý → số dư của *từng* thành viên bằng 0**, không chỉ tổng bằng 0. Ca này bắt được lỗi sai dấu ở công thức Mục 6.1, thứ mà bất biến "tổng bằng 0" không bao giờ bắt được vì tổng vẫn đúng khi hai số dư phân kỳ đối xứng.
- Chuyển đổi khứ hồi chuỗi → `BigInt` → chuỗi với số tiền lớn hơn `2^53` (ví dụ `"9007199254740993"`) → giá trị không đổi; chạy cùng ca đó qua `number` để làm đối chứng cho thấy vì sao phải dùng `BigInt`.
- Chuỗi không chuẩn hóa (`"007"`, `"1 000"`, `"1e5"`, `"12.5"`, `""`, `"-0"`) → DTO từ chối ngay, không lọt xuống tầng service. Ca `"12.5"` là quan trọng nhất: nếu lọt, cơ sở dữ liệu sẽ làm tròn mà không báo lỗi.
- **Kiểm thử theo thuộc tính (property test):** sinh ngẫu nhiên 1.000 nhóm với khoản chi và cách chia ngẫu nhiên → tổng số dư bằng 0 đúng trong **mọi** trường hợp, không ngoại lệ.

### Tầng 2 — Kiểm thử tích hợp cho luồng có transaction (~15 ca)

- Tạo khoản chi lỗi giữa chừng → transaction rollback sạch, không để lại dữ liệu rác.
- Sự kiện ngân hàng gửi trùng ba lần → chỉ ghi nhận **một** thanh toán.
- Sự kiện ngân hàng sai chữ ký → bị từ chối, không thay đổi dữ liệu, nhưng **vẫn ghi `WEBHOOK_EVENT`** làm bằng chứng.
- Sự kiện có dấu thời gian quá cũ → bị coi là phát lại và từ chối.
- **Lấy một sự kiện hợp lệ cũ, sửa `X-Timestamp` thành giờ hiện tại rồi gửi lại** → bị chặn ở lớp chữ ký, vì dấu thời gian nằm trong vùng ký.
- **Sự kiện xếp hàng 3 tiếng vì mất mạng, ký lại với dấu thời gian mới rồi gửi** → phải **qua được** cả lớp dấu thời gian lẫn lớp chữ ký.
- Sự kiện báo số tiền khác dự kiến → ghi `actual_amount` đúng số thực nhận, `amount` không đổi, số dư phản ánh phần còn lại.
- **Trùng khóa chống trùng nhưng `processed_at` còn NULL** (lần trước rollback giữa chừng) → **vẫn xử lý lại**, không trả 200 suông làm mất giao dịch.
- **Sự kiện tiền ra tới sau khi thanh toán đã `COMPLETED`** → ghi nhận rồi bỏ qua **im lặng**, không cảnh báo (ca bình thường của ma trận hai trục).
- **Sự kiện tiền vào tới khi thanh toán đã ở trạng thái cuối** → **có cảnh báo**, không tự đổi trạng thái.
- Thiết bị đã bị thu hồi gửi sự kiện → `401`, dù chữ ký đúng.
- Người gửi sự kiện tiền vào không phải `payeeMemberId` → `409` kèm log cảnh báo (QT-26).
- **Gọi lại tạo mã QR khi mã cũ còn hiệu lực** → trả về đúng mã cũ, không sinh mã mới.
- **Gọi với `refresh=true`, hoặc khi mã đã quá hạn** → mã cũ được đánh dấu thu hồi, sinh mã mới; hai mã không bao giờ cùng còn hiệu lực.
- **Tiền về mang mã đã thu hồi** → vẫn tra ngược ra đúng thanh toán và vẫn được đối soát (QT-29).
- Chạy ở mức log chi tiết nhất rồi tìm chuỗi chữ ký trong log → **không tìm thấy**.
- Sửa số tiền của khoản chi đã `LOCKED` → bị từ chối; sửa mô tả của đúng khoản chi đó → được ghi nhận và hiện trong nhật ký.
- Rời nhóm khi số dư khác 0 → bị từ chối.
- Xóa thành viên còn nợ → bị từ chối.
- Đăng xuất rồi dùng lại refresh token cũ → bị từ chối.
- Hai yêu cầu sửa cùng khoản chi với cùng số phiên bản → yêu cầu đến sau bị từ chối.
- Tạo thanh toán khi cả hai người đều có số dư bằng 0 → bị từ chối; sổ không cho phép thanh toán sinh ra nghĩa vụ.
- Tạo thanh toán vượt quá `min(hai số dư)` → bị từ chối, kể cả khi người trả đang nợ đủ nhiều ở nhóm khác.
- Tạo thanh toán thứ hai cho cùng một cặp khi bản ghi cũ còn `PENDING` → bị từ chối.
- Chủ nhóm rời nhóm khi chưa chuyển quyền → bị từ chối.
- Gửi lại cùng một thao tác ngoại tuyến hai lần với cùng khóa chống trùng → chỉ ghi một bản ghi.
- Hai yêu cầu tạo khoản chi **song song** cùng một khóa chống trùng → chỉ một khoản chi và một dòng khóa, không để lại phần chia rác; lần gửi lại không ghi nhật ký và không gửi thông báo lần hai.
- Khóa chống trùng đã thuộc người dùng khác → `409`; yêu cầu bị từ chối vì lỗi nghiệp vụ không để lại dòng khóa, nên gửi lại cùng khóa sau khi điều kiện đổi vẫn tạo được.
- Hoàn tất thanh toán khóa **mọi** khoản chi `ACTIVE` của nhóm và không đụng nhóm khác; lỗi giữa chừng thì rollback sạch, khoản chi vẫn `ACTIVE`; khoản chi tạo **sau** thanh toán vẫn `ACTIVE`.
- Hai transaction ghi cùng một nhóm chạy đồng thời → `revision` được cấp đúng thứ tự commit; khóa khoản chi khi thanh toán hoàn tất cũng làm tăng `revision`; `changes` trả cả khoản chi đã xóa.
- Gửi số tiền có phần thập phân (`"1.5"`) qua API → DTO từ chối; kèm một ca ghi thẳng xuống cơ sở dữ liệu để chứng minh cột `decimal(20, 0)` làm tròn âm thầm, tức lớp chặn ở DTO là bắt buộc chứ không thừa.
- Ghi số tiền âm xuống cột không âm → ràng buộc `CHECK (amount >= 0)` từ chối.
- Thống kê và lọc theo số tiền → kết quả khớp đúng với tổng tính lại bằng `BigInt` ở tầng service.

### Tầng 3 — Kiểm thử thủ công theo kịch bản demo

Chín kịch bản viết sẵn, chạy lại đầy đủ trước buổi bảo vệ. Kịch bản 3, 4 và 8 cần **hai máy Android thật** đã cấp quyền đọc thông báo và một tài khoản ngân hàng thật:

1. Nhóm du lịch 4 người, 6 khoản chi với đủ 3 kiểu chia, cân bằng công nợ bằng gợi ý tối ưu.
2. Nhóm ở trọ với chi tiêu định kỳ tiền điện cần xác nhận số tiền.
3. **A quét VietQR trên màn hình B bằng app ngân hàng thật, chuyển 2.000đ.** Thông báo hiện trên máy B, vài giây sau thanh toán tự chuyển `COMPLETED` và số dư cập nhật — **không ai gõ gì**. Chạy tiếp một lần nữa với số tiền **thiếu** để thấy hệ thống ghi đúng số thực nhận.
4. Dùng Postman: sửa một byte trong thân yêu cầu mà giữ nguyên chữ ký → `401`, và `WEBHOOK_EVENT` **vẫn ghi lại** yêu cầu giả mạo; gửi lại đúng một yêu cầu hợp lệ cũ → `200` nhưng số dư **không đổi**; lấy yêu cầu cũ sửa `X-Timestamp` thành giờ hiện tại → `401` ngay ở lớp chữ ký.
5. Khoản chi đã khóa: sửa **số tiền** bị từ chối, sửa **mô tả** thì được và hiện ngay trong nhật ký; sau đó sửa con số sai bằng một khoản chi bù có mô tả rõ ràng.
6. Nhóm 3 người, A trả 90.000 chia đều nên B và C mỗi người nợ 30.000. **B bấm "Thanh toán trong hệ thống" 30.000** → quét QR trả → sự kiện ngân hàng về → **số dư B về đúng 0**. Thử cho B trả tiếp khi đã hết nợ → bị từ chối kèm giải thích (QT-17). Kịch bản này chạy qua QĐ-3, phạm vi khóa từng trường, trần số tiền thanh toán, và công thức số dư ở Mục 6.1.
7. **Bật chế độ máy bay**, tạo hai khoản chi, tắt chế độ máy bay và cho cả lớp thấy chúng tự đồng bộ lên máy chủ. Đây là kịch bản gây ấn tượng nhất và cũng đúng trọng tâm môn Lập trình di động.
8. **Tắt thông báo ngân hàng trên máy người nhận**, rồi chuyển tiền từ máy người trả đang bật lắng nghe → màn hình người trả đổi ngay sang *"đã ghi nhận · đang xử lý"* mà không ai bấm gì, sau 2 phút đổi sang *"chờ xác nhận"*. Tắt lắng nghe **cả hai máy** → màn QR đã cảnh báo trước rằng sẽ phải xác nhận thủ công, và đường thủ công chạy đúng như cũ. Chứng minh **không có điểm hỏng duy nhất**.
9. Sửa biểu thức trích xuất của một ngân hàng thành biểu thức sai, chuyển tiền → sự kiện không parse được nhưng **vẫn giữ nguyên văn bản**; vào màn quản trị sửa lại rồi bấm **Xử lý lại** → thanh toán hoàn tất. Chứng minh ngân hàng đổi định dạng thông báo **không làm mất giao dịch**.

### Tiêu chí nghiệm thu mỗi mốc

Một mốc chỉ được coi là hoàn thành khi hội đủ ba điều kiện: kiểm thử Tầng 1 và Tầng 2 của mốc đó đều xanh; ứng dụng chạy được trên **thiết bị thật**, không chỉ máy ảo; và có dữ liệu mẫu để demo ngay mà không phải nhập tay.

---

## 14. Rủi ro và biện pháp

| Rủi ro | Mức độ | Biện pháp |
| --- | --- | --- |
| Sai lệch tiền lẻ khi chia | Cao | Số nguyên VND trên cột `decimal` (QĐ-7, Mục 6.6) + tính bằng `BigInt` + quy tắc dồn dư cố định + property test Tầng 1 |
| Cột `decimal(20, 0)` làm tròn âm thầm giá trị thập phân lọt xuống | Trung bình | DTO từ chối mọi số tiền có dấu thập phân (QT-24); ca kiểm thử Tầng 2 dành riêng cho tình huống này; `CHECK (amount >= 0)` chặn phần còn lại |
| Cổng lắng nghe không hoạt động đúng lúc demo | Cao | Đường lui xác nhận thủ công luôn tồn tại; ma trận hai trục ở Mục 7.5 bảo đảm không có điểm hỏng duy nhất; kịch bản demo không phụ thuộc hoàn toàn vào việc đọc được thông báo |
| **Demo phụ thuộc máy Android thật và tài khoản ngân hàng thật** | Cao | Chuẩn bị sẵn hai máy đã cấp quyền và đã đăng ký thiết bị, thử trước buổi demo; quay sẵn video dự phòng; luôn còn đường thủ công để diễn tiếp nếu thiết bị hỏng |
| **Ngân hàng đổi định dạng thông báo bất cứ lúc nào** — định dạng này không được ngân hàng công bố và không có cam kết giữ nguyên | Cao | Đưa toàn bộ biểu thức trích xuất vào bảng `BANK_RULE` thay vì mã nguồn, sửa được từ màn quản trị mà không phát hành lại ứng dụng; sự kiện không parse được vẫn giữ nguyên văn bản để xử lý lại sau khi sửa quy tắc, nên **không mất giao dịch** |
| **Mã QR đã sinh ra không thể vô hiệu hóa thật** — người dùng chụp màn hình mã cũ vẫn chuyển tiền được | Trung bình | Chấp nhận và thiết kế theo đúng sự thật đó: tiền về bằng mã đã thu hồi vẫn được đối soát (QT-29); sự kiện tiền vào khi thanh toán đã ở trạng thái cuối thì cảnh báo cho cả hai bên thay vì âm thầm bỏ qua |
| **Người trả chuyển khoản bằng máy khác** nên trục tiền-ra chết vĩnh viễn, trong khi trạng thái quyền vẫn báo "đã bật" → hệ thống im lặng, người dùng chờ phản hồi không bao giờ tới | Trung bình | Không thêm nhánh nghiệp vụ — ca này rơi đúng vào ô đã có của ma trận hai trục. Chỉ bổ sung **phát hiện**: lắng nghe ghi lại đã từng thấy thông báo ngân hàng nào trên máy chưa, chưa từng thì màn QR nói trước rằng cần bấm xác nhận thủ công. Không dùng `PackageManager` vì Android 11 lọc tầm nhìn gói và danh sách ngân hàng là động |
| 5 người xung đột trên schema | Cao | BE-1 chốt schema tuần 1; một người duy nhất merge migration |
| Lõi tài chính có lỗi phát hiện muộn | Cao | Người viết không tự kiểm thử; property test chạy từ tuần 3 |
| Mốc 3 trễ hạn | Trung bình | Mốc 1 và 2 đã đủ tạo thành sản phẩm hoàn chỉnh; Mốc 3 cắt được từng phần mà không vỡ hệ thống |
| Người dùng không có tài khoản Google khi demo | Trung bình | Đường đăng nhập demo bằng email và mật khẩu (Mục 7.1) |
| Sa đà vào tính năng AI đã hoãn | Trung bình | Đưa dứt khoát vào chương "Hướng phát triển", không viết code |
| Đồng bộ ngoại tuyến sinh dữ liệu trùng hoặc sai lệch | Cao | Khóa chống trùng cho mọi thao tác chờ gửi (QT-23); cấm tạo thanh toán khi ngoại tuyến (QT-22); chốt cách xử lý xung đột trước khi viết mã (Mục 7.14) |
| Kho cục bộ sót bản ghi khiến số dư tự tính sai mà không ai biết | Cao | Đồng bộ theo `revision` cấp đúng thứ tự commit thay vì `updated_at`; đối chiếu số dư với máy chủ mỗi lần mở nhóm, lệch thì kéo lại toàn bộ và ghi log (Mục 7.14); thanh toán luôn được QT-17 kiểm lại ở máy chủ |
| Yêu cầu thanh toán bị dùng để tạo nợ khống | Thấp | Giới hạn `min(hai số dư)` chặn ngay tại lúc tạo (QT-17); mỗi cặp tối đa một yêu cầu `PENDING` (QT-18); bất biến "thanh toán không sinh nghĩa vụ" được kiểm tự động (Mục 6.2) |

---

## 15. Hướng phát triển

Các nội dung sau nằm ngoài phạm vi triển khai nhưng nên được trình bày trong báo cáo như định hướng mở rộng:

- Nhận diện hóa đơn từ ảnh hoặc giọng nói, dùng AI tự động tạo khoản chi.
- Trợ lý AI giải đáp thắc mắc về hệ thống và gợi ý kế hoạch chi tiêu cho nhóm.
- Hỗ trợ thành viên chưa có tài khoản (tách khái niệm thành viên khỏi tài khoản, liên kết sau khi họ đăng ký).
- Cấn trừ công nợ xuyên nhóm *có hiệu lực thanh toán*: một lần trả tiền tự phân bổ ngược vào số dư của nhiều nhóm. Trong phạm vi hiện tại, con số xuyên nhóm ở Mục 7.15 chỉ để hiển thị và nhắc nợ.
- Đa tiền tệ với tỷ giá tại thời điểm chi.
- Tích hợp ví điện tử và cổng thanh toán thật.
- Tách `notifications` thành service độc lập khi lượng thông báo tăng.
- **Sinh biểu thức trích xuất bằng LLM**: admin dán vài thông báo mẫu của một ngân hàng mới, hệ thống đề xuất sẵn cặp biểu thức vào/ra thay vì phải viết tay. Chỉ là bước *đề xuất* — người vẫn duyệt và chạy thử trước khi lưu, vì đây là đường tiền.
- **Hỗ trợ iOS cho cổng lắng nghe** khi nào Apple mở API đọc thông báo. Hiện iOS không cho ứng dụng bên thứ ba đọc thông báo của ứng dụng khác, nên trục tự động chỉ chạy trên Android; người dùng iOS đi đường xác nhận thủ công.

---

## Phụ lục A — Hiện trạng triển khai (2026-11-24)

Đối chiếu mã nguồn `backend/src/modules` và `mobile/lib` ngày 2026-11-24 (lần trước 2026-11-16). Chi tiết từng chức năng người dùng ở [chuc-nang-he-thong.md](../../chuc-nang-he-thong.md); thiết kế chi tiết đã chốt của từng phân hệ ở [thiet-ke-tong-the.md](../../thiet-ke-tong-the.md).

| Mục | Trạng thái | Ghi chú |
| --- | --- | --- |
| 6. Lõi số dư, 3 kiểu chia, tối ưu thanh toán | Đã làm | Số dư cộng bằng SQL trên `decimal`, không lưu |
| 7.1 Xác thực | Đã làm | + giới hạn đăng nhập 10 lần/phút. Thiếu nút đăng xuất mọi thiết bị |
| 7.2 Kết bạn, mời vào nhóm | Đã làm | Duyệt theo cấu hình nhóm, không theo loại lời mời; chưa quét QR trong ứng dụng |
| 7.3 Nhãn nhóm | Đã làm | Từ 2026-11-24: chọn nhãn khi tạo nhóm ("Loại nhóm"), gắn/gỡ có nút Lưu, quản lý (xóa hẳn) riêng, lọc bằng dropdown. Chưa dùng biểu tượng, chưa đổi tên/màu |
| 7.4 Khoản chi | Đã làm | Chưa có danh mục trên ứng dụng; chưa mở form sửa phần chữ của khoản `LOCKED` |
| 7.5 Thanh toán, VietQR, nhắc nợ cá nhân | Đã làm | Yêu cầu thanh toán tay đã gỡ. Có màn *Lịch sử thanh toán* ở tab Bạn bè (mọi thanh toán đã hoàn tất, mọi nhóm). Luồng QR chặn sớm khi người nhận chưa có tài khoản nhận tiền |
| 7.5 Ghi khoản ngoài nhóm (tab "Chi riêng") | Đã làm | Nhóm ẩn `kind = HIDDEN` theo tập người; thay cho module `PersonalDebts` |
| 7.6 Chi tiêu định kỳ | Đã làm | Theo Phần B spec 2026-11-10 |
| 7.7 Thông báo | Đã làm | FCM + hộp thư, 13 loại; không có email |
| 7.8 Nhật ký nhóm | Đã làm | Ứng dụng hiện 20 sự kiện gần nhất |
| 7.9 Thống kê | Backend | Chưa có giao diện; tab "Sắp ra mắt" trong chi tiết nhóm đã gỡ (2026-11-24) |
| 7.10 Quản trị | Một phần | Kênh chia sẻ, cài đặt ứng dụng, ngân hàng, thông báo hệ thống, phản hồi — trong ứng dụng di động. Chưa có giao diện quản lý người dùng (API khóa đã có) |
| 7.11 Tìm kiếm, lọc | Đã làm | Chưa lọc theo danh mục |
| 7.12 Chuyển quyền, rời nhóm | Đã làm | + xóa thành viên (QT-08) |
| 7.13 Lưu trữ, xuất bảng kê | Backend lưu trữ | Chưa có giao diện lưu trữ; chưa có xuất CSV/PDF |
| 7.14 Ngoại tuyến | Đã làm | Đọc local-first, hàng đợi tạo/sửa/xóa, xung đột G3-8; chưa đồng bộ khi ứng dụng tắt hẳn |
| 7.15 Tổng nợ với bạn bè | Đã làm | Tính theo gợi ý thanh toán (sửa 2026-11-19), dùng chung với tab Chi riêng |
| 8. Hạ tầng | Khác sơ đồ | Không Redis/BullMQ/email; việc nền bằng `@nestjs/schedule`; ảnh trên Cloudinary; log Better Stack |
| Bổ sung ngoài đặc tả | Đã làm | Trang chủ số liệu thật + màn *Bạn cần trả*; giao diện Sáng/Tối/Theo hệ thống; ẩn/hiện số tiền; phản hồi người dùng |
