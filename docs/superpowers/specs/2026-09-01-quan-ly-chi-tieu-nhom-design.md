# Thiết kế hệ thống: Ứng dụng quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm

**Ngày:** 2026-09-01
**Loại tài liệu:** Đặc tả thiết kế (design spec)
**Bối cảnh:** Đồ án môn Lập trình di động — nhóm 5 người, 12–15 tuần
**Stack:** Flutter (mobile) · NestJS + PostgreSQL (backend) · Redis · Mock Payment Gateway

> Tài liệu này **không** bao gồm thiết kế cơ sở dữ liệu chi tiết (bảng, cột, khóa, index). Phần đó do nhóm phát triển tự thiết kế dựa trên mô hình khái niệm ở Mục 5.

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

Tạo và quản lý nhóm chi tiêu; kết bạn; ghi nhận khoản chi với nhiều kiểu chia; tìm kiếm và lọc khoản chi; tính số dư và gợi ý thanh toán tối ưu; tổng nợ song phương với từng bạn bè cộng dồn qua mọi nhóm chung kèm nhắc nợ; yêu cầu thanh toán giữa các thành viên; ghi nhận thanh toán (tự động qua webhook hoặc thủ công); chi tiêu định kỳ; chuyển quyền chủ nhóm; lưu trữ/bỏ lưu trữ nhóm và xuất bảng kê CSV/PDF; hoạt động được khi mất kết nối; thông báo đẩy và email; nhật ký nhóm bất biến; thống kê và biểu đồ; trang quản trị nội bộ chỉ-đọc.

### Ngoài phạm vi

Kết nối tài khoản ngân hàng thật, chuyển tiền tự động, thanh toán trực tuyến thương mại, quản lý đầu tư cá nhân. Hệ thống **không giữ tiền và không thực hiện giao dịch tài chính**; nó chỉ ghi nhận việc chuyển tiền đã xảy ra bên ngoài.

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
| **QĐ-1** | **Sổ nợ cấn trừ trong phạm vi từng nhóm**; ngoài ra có thêm **tổng nợ song phương cộng dồn xuyên nhóm giữa hai người bạn — chỉ để hiển thị và nhắc nợ**, không phải một sổ nợ thứ hai | Mỗi nhóm vẫn là một sổ khép kín, luôn thỏa mãn `Σ số dư = 0`: dễ chứng minh đúng, dễ kiểm thử, dễ giải thích. Mọi `SETTLEMENT` vẫn thuộc đúng một nhóm và chỉ đổi số dư của nhóm đó, nên không có chuyện một lần trả tiền phải phân bổ ngược vào nhiều nhóm. Con số xuyên nhóm ở Mục 7.15 là một view tính lại mỗi lần gọi, chỉ cộng dồn tương tác **trực tiếp** giữa đúng hai người qua các nhóm chung; nó không được lưu, không suy ra qua bên thứ ba, và không dùng để quyết định ai trả ai — kế hoạch thanh toán vẫn do Mục 6.5 sinh ra trong từng nhóm |
| **QĐ-2** | **Số dư ròng là nguồn sự thật**, không lưu quan hệ nợ theo từng cặp | Thanh toán tối ưu sinh ra giao dịch giữa hai người vốn không nợ nhau trực tiếp (A nợ B, B nợ C, A sẽ trả C dù A nợ B). Mô hình nợ theo cặp mâu thuẫn với chính tính năng này |
| **QĐ-3** | **Khoản chi bị khóa sau khi phát sinh thanh toán**; sửa sai bằng khoản chi mới, không sửa bản ghi cũ | Nếu sửa được khoản chi sau khi người khác đã chuyển tiền dựa trên số dư cũ, hệ thống tạo ra tranh chấp mới. Ghi thêm chứ không ghi đè là cách kế toán chuẩn giải quyết việc này, và nó không cần thực thể nào mới: sai ở đâu thì tạo một **khoản chi mới** ghi rõ trong mô tả rằng nó bù cho khoản nào. Không có loại bút toán điều chỉnh riêng, không có tham chiếu ngược, và **không có số tiền âm ở bất kỳ đâu** |
| **QĐ-4** | **Mọi thành viên nhóm phải là tài khoản đã đăng ký** | Đơn giản hóa mô hình dữ liệu và luồng xác thực. Đánh đổi: người chưa cài ứng dụng không thể tham gia nhóm — bù lại bằng luồng mời qua QR và deep link thật mượt |
| **QĐ-5** | **Tích hợp thanh toán bằng Mock Payment Gateway tự xây**, kèm đường lui xác nhận thủ công | Cho phép trình diễn trọn vẹn kiến trúc webhook (ký HMAC, chống trùng, chống phát lại, đối soát) mà không phụ thuộc dịch vụ bên thứ ba và không xử lý tiền thật |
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
- **SETTLEMENT** — một lần chuyển tiền giữa hai thành viên: người trả, người nhận, số tiền, phương thức, trạng thái, **người tạo**, thời điểm xác nhận. Một bản ghi `PENDING` do **chủ nợ** tạo ra chính là một *yêu cầu thanh toán* (Mục 7.5) — không có thực thể riêng cho việc đó.
- **PAYMENT_INTENT** — yêu cầu thanh toán do hệ thống sinh ra kèm mã tham chiếu duy nhất và mã QR, dùng để đối soát webhook với đúng khoản thanh toán.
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
4. **Thanh toán chỉ triệt tiêu nghĩa vụ, không bao giờ tạo ra nghĩa vụ mới.** Mọi nghĩa vụ trong nhóm sinh ra từ `EXPENSE`; `SETTLEMENT` chỉ làm nghĩa vụ đã có tiến về 0. Hệ quả trực tiếp của bất biến này là giới hạn của yêu cầu thanh toán ở Mục 7.5.
5. Mọi số tiền là số nguyên không âm, đơn vị VND, lưu bằng kiểu `decimal` với phần thập phân bằng 0 và đi qua tầng ứng dụng dưới dạng chuỗi (Mục 6.6).

### 6.3 Quy tắc phân bổ đồng lẻ

Chia 100.000đ cho 3 người không ra số nguyên. Quy tắc cố định: chia phần nguyên cho tất cả, **phần dư dồn hết cho người đã trả tiền**.

> 100.000 ÷ 3 → người trả chịu **33.334**, hai người còn lại chịu **33.333**. Tổng đúng bằng 100.000.

Lý do dồn cho người trả: họ là người chủ động chi, việc chịu thêm vài đồng lẻ dễ được chấp nhận hơn là một quy tắc ngẫu nhiên.

**Trường hợp trả hộ (Mục 7.4): người trả không nằm trong danh sách chia.** Khi đó người trả không có phần chia nào để nhận phần dư — phần dư dồn cho **người đầu tiên trong danh sách chia**, theo đúng thứ tự dữ liệu gửi lên (cố định, không ngẫu nhiên, để cùng một yêu cầu luôn cho cùng một kết quả). Người này không hề trả tiền nhưng lại gánh thêm 1 vài đồng do làm tròn, nên **giao diện hiển thị khoản chi phải chú thích rõ khoản chênh lệch này** (ví dụ ghi chú nhỏ cạnh phần chia của người đó) để tránh gây hiểu lầm là tính sai.

### 6.4 Bốn kiểu chia tiền

| Kiểu | Đầu vào | Kiểm tra hợp lệ |
| --- | --- | --- |
| **Chia đều** | Danh sách người tham gia | Ít nhất một người |
| **Số tiền cụ thể** | Số tiền cho từng người | Tổng phải **bằng đúng** số tiền khoản chi, sai thì báo lỗi |
| **Theo phần trăm** | Tỷ lệ cho từng người | Tổng phải **bằng đúng 100%**, sai thì báo lỗi; phần dư sau quy đổi dồn cho người trả |
| **Theo suất** | Số suất cho từng người (ví dụ người lớn 2 suất, trẻ em 1 suất) | Tổng số suất > 0 |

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

Danh sách gợi ý này được **tính lại mỗi lần hiển thị** và không lưu xuống đâu cả. Màn kế hoạch thanh toán còn một mục thứ hai nằm tách rời bên cạnh nó — các yêu cầu thanh toán do thành viên tự tạo (Mục 7.5). Thuật toán ở mục này không biết gì về các yêu cầu đó và không cần biết.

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

### 7.2 Kết bạn và mời vào nhóm

**Quyết định cập nhật (thay cho bản nháp token/QR ban đầu).** Gửi lời mời kết bạn **trực tiếp bằng userId**, giống Facebook: lời mời ở trạng thái PENDING và **không hết hạn**, tồn tại tới khi được chấp nhận, từ chối, hoặc một trong hai bên xóa bạn. Bỏ hẳn cơ chế token dùng chung/QR ban đầu vì hai lý do: (1) ngay cả mô hình Locket cũng không kết bạn ngay khi quét — vẫn tạo ra một lời mời chờ xác nhận, nên token không né được bước chấp nhận; (2) việc mời người **chưa cài ứng dụng** qua link công khai là một bài toán khác (chuỗi cài-đặt-trễ, App Links/Universal Links), tách riêng ở phần "Mời vào nhóm" bên dưới.

**Kết bạn qua deep link cá nhân.** Mỗi tài khoản có một deep link cố định dạng `group_expense://friend/<userId>` — tĩnh, dùng lại được, không hết hạn, vì `userId` (UUID) đã đủ dài để không đoán được nên không cần mã hóa hay token riêng. Khi quét/mở link, ứng dụng hiện trước thông tin công khai của người đó (tên, ảnh đại diện) kèm nút "Thêm bạn bè"; bấm nút này gọi đúng luồng gửi lời mời kết bạn ở trên — không có API hay bảng dữ liệu riêng cho "link mời".

**Chia sẻ liên kết kết bạn.** Nút chia sẻ mở một bảng chọn kênh (SMS, Zalo, "Khác"...) thay vì luôn dùng share sheet của hệ điều hành. Danh sách kênh và cách mở từng kênh **lấy từ dữ liệu do quản trị viên cấu hình** (Mục 7.10), không viết cứng trong ứng dụng — thêm một kênh mới không cần sửa mã nguồn hay phát hành lại ứng dụng. Ứng dụng chỉ biết sẵn ba kiểu hành vi chung:

- `url_template` — mở một URL dựng từ mẫu, thay `{link}` bằng liên kết đã mã hóa URL. Ví dụ SMS `sms:?body={link}`, Telegram `https://t.me/share/url?url={link}`.
- `copy_then_open` — sao chép liên kết vào clipboard rồi mở URL, kèm hướng dẫn dán thủ công. Dành cho các ứng dụng không nhận nội dung chia sẻ từ bên ngoài, điển hình là Zalo (`zalo://`) — Zalo không cung cấp API chia sẻ kèm nội dung công khai cho bên thứ ba.
- `system_share` — mở share sheet của hệ điều hành.

Nếu mở URL thất bại (máy không cài ứng dụng tương ứng), ứng dụng lùi về share sheet của hệ điều hành. Giới hạn của cách làm này: một kênh cần kiểu hành vi thực sự mới (ví dụ bắt buộc tích hợp SDK riêng của một ứng dụng) vẫn phải sửa mã nguồn — nhưng phần lớn ứng dụng nhắn tin phổ biến đều rơi vào một trong ba kiểu trên.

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

Cả hai đều mang một **token ngẫu nhiên** trong URL (`group_expense://group-invite/<token>`), không mang `groupId` trần: nếu dùng `groupId`, ai cầm được id nhóm (từ log, ảnh chụp màn hình...) cũng xem được thông tin nhóm và trưởng nhóm không có cách nào tắt đi. Token cho phép vô hiệu hóa bất cứ lúc nào.

**Xem trước không cần đăng nhập, vào nhóm thì bắt buộc.** Mở link hay quét QR khi chưa đăng nhập vẫn thấy được tên, ảnh và số thành viên của nhóm (không thấy danh sách thành viên), để người dùng biết mình đang được mời vào đâu trước khi quyết định đăng nhập. Bấm "Gửi yêu cầu vào nhóm" (deep link) hoặc "Vào nhóm" (QR) mà chưa đăng nhập thì ứng dụng chuyển tới màn đăng nhập, đăng nhập xong **quay lại đúng lời mời đó** để hoàn tất thao tác.

Vì mọi thành viên bắt buộc phải có tài khoản (QĐ-4), luồng mời cần được đầu tư kỹ: người **chưa cài ứng dụng** bấm link hay quét QR phải được đưa tới cửa hàng ứng dụng, và sau khi cài và đăng nhập lần đầu thì **mở lại đúng lời mời đó** — vào thẳng nhóm với QR, gửi yêu cầu với deep link. Đây là hạng mục bắt buộc của Mốc 2, không phải tùy chọn.

### 7.3 Nhãn nhóm

Người dùng tự tạo nhãn với tên, biểu tượng và màu để gom nhóm theo mục đích cá nhân — ví dụ nhãn "Du lịch" chứa nhóm "Đà Lạt tháng 3" và "Phú Quốc tháng 7".

Nhãn **thuộc sở hữu riêng và chỉ chủ sở hữu nhìn thấy**. Cùng một nhóm có thể được mỗi người gắn nhãn khác nhau mà không ảnh hưởng lẫn nhau.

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

### 7.5 Ghi nhận thanh toán

Hai đường ghi nhận, luôn tồn tại song song:

**Đường tự động — Thanh toán trong hệ thống (qua Mock Payment Gateway VietQR):** người nợ chọn khoản nợ và bấm **"Thanh toán trong hệ thống"**. Hệ thống khởi tạo `PAYMENT_INTENT` và hiển thị mã QR theo chuẩn VietQR chứa mã tham chiếu duy nhất. Người nợ có thể quét mã qua app ngân hàng hoặc bấm nút **"⚡ Giả lập thanh toán ngay"** được tích hợp sẵn ngay trên màn hình mobile để trigger webhook test về máy chủ. Máy chủ tiếp nhận webhook, kiểm tra chữ ký HMAC-SHA256 & khóa chống trùng (`idempotency_key`), sau đó tự động chuyển trạng thái `SETTLEMENT` sang `COMPLETED` và khóa tất cả các khoản chi `ACTIVE` của nhóm tại thời điểm đó (theo QĐ-3).

**Đường thủ công — Đã thanh toán ngoài hệ thống (Xác nhận 2 bước):** dành cho trường hợp người nợ đã chuyển khoản riêng hoặc trả tiền mặt bên ngoài. 
1. Người nợ bấm **"Tôi đã thanh toán ngoài hệ thống"**. Bản ghi `SETTLEMENT` được ghi nhận với phương thức `MANUAL` và chuyển sang trạng thái `AWAITING_CONFIRMATION`. Hệ thống lập tức gửi thông báo đẩy/email cho người nhận (chủ nợ).
2. Người nhận mở ứng dụng và nhìn thấy thẻ thông báo yêu cầu xác nhận. Người nhận bấm **"Xác nhận đã nhận"** -> bản ghi chuyển sang `COMPLETED` và tự động khóa các khoản chi `ACTIVE` trong nhóm; nếu bấm **"Từ chối"** -> bản ghi chuyển sang `REJECTED` và số dư không thay đổi. Đây là **đường lui bắt buộc** vừa giúp linh hoạt vừa đảm bảo tính an toàn, chống việc báo sai/báo láo ngoài hệ thống.

**Yêu cầu thanh toán.** Ngoài các gợi ý do Mục 6.5 sinh ra, một thành viên **đang được nhóm nợ** có thể tự tạo một yêu cầu trỏ tới một thành viên **đang nợ nhóm**. Về mặt dữ liệu, yêu cầu chính là một `SETTLEMENT` ở trạng thái `PENDING` do chủ nợ tạo — không thực thể mới, không trạng thái mới, vì Mục 9 đã dùng sẵn `SETTLEMENT (PENDING)` cho luồng cổng thanh toán.

*Bản ghi là bất biến.* Số tiền cố định tại thời điểm tạo và **không bao giờ được cập nhật**. Nó ghi lại một sự kiện — "B yêu cầu A trả 50.000 lúc T" — chứ không phải một con số nợ đang biến thiên. Nhờ vậy không có chuyện ghi đè, không có chạy đua giữa lúc trả tiền và lúc nhóm phát sinh khoản chi mới, và không bao giờ xuất hiện số tiền âm. Số nợ thực tế vẫn được tính lại từ Mục 6.1 mỗi lần hiển thị. Muốn đòi thêm thì tạo yêu cầu khác, không sửa yêu cầu cũ.

*Giới hạn số tiền* — đây là thứ giữ cho bất biến 4 ở Mục 6.2 không bị phá:

```
số tiền yêu cầu ≤ min( |số dư người được yêu cầu|  nếu số dư đó âm,     ngược lại 0
                     ,  số dư người yêu cầu        nếu số dư đó dương,  ngược lại 0 )
```

| Số dư hiện tại | A đòi B 50.000 | Kết quả |
| --- | --- | --- |
| A `0`, B `0` | `min(0, 0) = 0` | **Từ chối.** "B đang không nợ nhóm khoản nào. Nếu có chi phí phát sinh, hãy tạo khoản chi mới." |
| A `+100.000`, B `−50.000`, C `−50.000` | `min(50, 100) = 50` | Cho phép |
| A `+30.000`, B `−50.000`, C `+20.000` | `min(50, 30) = 30` | Chỉ cho đòi 30.000 — A chỉ được nhóm nợ 30.000, phần còn lại của B là của C |

Ca thứ nhất là lý do tồn tại của giới hạn này: nếu cho phép, B chuyển 50.000 và sổ ghi đúng những gì nó thấy — B vừa cho A tiền mà không vì nghĩa vụ nào, nên A trở thành người nợ B. Số dư nhóm không bao giờ về 0 được nữa. **Chi phí phát sinh là khoản chi, phải vào bằng `EXPENSE`.** Ca thứ ba cho thấy vì sao phải dùng `min` chứ không chỉ kiểm "B có nợ không": chỉ kiểm một vế thì A đòi được 50.000 và tự biến mình thành người nợ nhóm 20.000 — vẫn là nghĩa vụ sinh ra từ thanh toán, chỉ nhỏ hơn.

*Chỉ kiểm tại lúc tạo yêu cầu, không kiểm lúc tiền về.* Khi webhook báo tiền đã đến thì tiền đã đến thật, không thể từ chối. Trường hợp đó rơi vào đúng quy tắc "chuyển sai số tiền" ngay bên dưới.

*Các ràng buộc còn lại.* Mỗi cặp thành viên trong một nhóm chỉ được có **tối đa một** yêu cầu `PENDING`, để danh sách kế hoạch không bị làm loạn. Yêu cầu kết thúc khi người được yêu cầu bấm trả — đi tiếp vào một trong hai đường ghi nhận ở trên — hoặc bấm từ chối; người tạo cũng hủy được yêu cầu của mình. Mọi bước đều vào nhật ký nhóm. Khi yêu cầu hoàn tất, nó khóa các khoản chi `ACTIVE` giống hệt mọi thanh toán khác (QĐ-3).

**Màn kế hoạch thanh toán có hai mục tách rời:** *Yêu cầu từ thành viên* và *Gợi ý của hệ thống*. Thuật toán Mục 6.5 giữ nguyên, chạy trên số dư thật và không trừ đi các yêu cầu đang chờ. Hai mục vì thế có thể trùng nhau, và điều đó chấp nhận được: trả trùng chỉ làm số dư đảo chiều, đúng như quy tắc ngay dưới đây, và lần hiển thị sau sẽ tự phản ánh.

**Xử lý chuyển sai số tiền:** hệ thống luôn ghi nhận **đúng số tiền thực nhận** từ webhook, không giả định người dùng chuyển đúng. Nếu chuyển thiếu, phần còn lại vẫn nằm trong số dư; nếu chuyển thừa, số dư đảo chiều. Không có trường hợp ngoại lệ nào cần xử lý riêng vì số dư tự phản ánh đúng thực tế.

### 7.6 Chi tiêu định kỳ

Chủ nhóm tạo quy tắc định kỳ cho các dịch vụ lặp lại như tiền mạng, tiền nước, tiền nhà.

Điểm mấu chốt: **số tiền của nhiều dịch vụ thay đổi theo tháng** (tiền điện, tiền nước). Do đó quy tắc định kỳ có hai chế độ:

- **Cần xác nhận** (mặc định cho dịch vụ biến động): đến hạn, hệ thống nhắc người phụ trách nhập số tiền thực. Chỉ khi xác nhận xong mới sinh khoản chi và tính công nợ.
- **Tự động** (cho dịch vụ cố định như tiền nhà, tiền mạng): đến hạn, hệ thống tự sinh khoản chi với số tiền đã định và thông báo cho cả nhóm.

### 7.7 Thông báo

Thông báo đẩy qua Firebase Cloud Messaging(optional nếu đủ thời gian triển khai), kèm email cho các sự kiện quan trọng. Các sự kiện phát sinh thông báo: lời mời kết bạn, được thêm vào nhóm, có khoản chi mới liên quan tới mình, có người ghi nhận mình đã trả tiền, nhắc nợ, thanh toán được xác nhận, chi tiêu định kỳ đến hạn.

Người dùng bật tắt được từng loại thông báo. Chức năng nhắc nợ có **giới hạn tần suất** (mỗi cặp người tối đa một lần mỗi ngày) để tránh biến ứng dụng thành công cụ làm phiền.

### 7.8 Nhật ký nhóm

Ghi nhận mọi thao tác ảnh hưởng tới tài chính nhóm: tạo, sửa, xóa khoản chi; ghi nhận và xác nhận thanh toán; thêm và xóa thành viên; thay đổi quy tắc định kỳ.

Nhật ký là **chỉ thêm**: không có API sửa, không có API xóa, kể cả cho chủ nhóm và quản trị viên. Toàn bộ thành viên nhóm đều xem được.

### 7.9 Thống kê

Tổng chi tiêu của nhóm theo khoảng thời gian; phân bổ theo danh mục (biểu đồ tròn); diễn biến theo thời gian (biểu đồ cột hoặc đường); so sánh mức đóng góp giữa các thành viên; và ở cấp cá nhân, tổng chi tiêu của bản thân trên tất cả các nhóm.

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
- **Hai khối chưa triển khai, hiển thị placeholder.** Màn quản trị có sẵn hai mục **"Cấu hình hệ thống"** và **"Đẩy thông báo"**, hiện chỉ hiển thị nhãn "đang trong quá trình phát triển", chưa có chức năng thật:
  - *Đẩy thông báo* cần cả một hạ tầng chưa tồn tại: tích hợp Firebase Cloud Messaging, bảng lưu device token theo người dùng, và hàng đợi xử lý (cùng loại hạ tầng mà Mục 7.7 và module kết bạn ở Mục 7.2 đang chờ — xem `FriendNotificationDispatcher` no-op trong mã nguồn). Không xây dở phần này để tránh tạo ra một hạ tầng nửa vời khó dùng lại đúng cách khi làm thật.
  - *Cấu hình hệ thống* nói chung chưa có mục cụ thể nào khác ngoài kênh chia sẻ; để ngỏ, bổ sung dần khi phát sinh nhu cầu.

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
- **Đọc (dữ liệu do người khác thay đổi):** **pull**, không dùng kênh đẩy (push/WebSocket) — bài toán này là xem số liệu khi mở app, không phải trò chuyện thời gian thực, nên không cần thêm hạ tầng ngoài REST API + hàng đợi đã chọn ở QĐ-6. Pull lại xảy ra khi: mở màn hình / app quay lại foreground; ngay sau khi tự mình ghi một khoản chi; định kỳ mỗi **30 giây** trong lúc màn hình khoản chi đang mở ở foreground (dừng khi xuống nền, để không tốn pin và dữ liệu di động); và khi mạng vừa có lại.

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
        T["Định kỳ 30s khi màn hình<br/>khoản chi đang mở"] --> R
        V["Mạng vừa có lại"] --> R
        R --> U["Cập nhật kho local storage cục bộ<br/>(xóa khoản đã DELETED, upsert phần còn lại)<br/>lưu revision mới"]
        U --> W["Màn hình đọc kho,<br/>tự tính số dư và tổng"]
    end
```

**Số dư khi tạo thanh toán luôn mới nhất, không dùng bản đã pull định kỳ.** Vì tạo thanh toán bắt buộc phải có mạng (QT-22), màn hình tạo thanh toán **chạy một lượt đồng bộ ngay khi mở**, rồi mới tự tính số dư để gợi ý số tiền, thay vì dùng số đã pull định kỳ trước đó. Trường hợp số dư giảm giữa lúc mở màn hình và lúc bấm xác nhận (ví dụ người kia vừa trả bớt) đã được QT-17 chặn sẵn ("kiểm tại lúc tạo"): thao tác bị từ chối, người dùng phải tạo lại theo số dư mới. Trường hợp số dư tăng lên không cần xử lý gì thêm — thanh toán thấp hơn số dư mới vẫn là thanh toán một phần hợp lệ, và số dư còn lại tự hiện đúng ở lần pull kế tiếp.

**Xử lý xung đột (đã chốt).** Xung đột ngoại tuyến rơi vào hai mức, xử lý khác nhau.

**Mức 1 — trạng thái khoản chi đã đổi (`LOCKED`).** Nếu trong lúc thiết bị mất mạng nhóm phát sinh thanh toán, khoản chi chuyển sang `LOCKED`: thao tác chờ đồng bộ sửa **số tiền, kiểu chia, người trả, danh sách người chịu** hoặc **xóa** bị từ chối hẳn; thao tác sửa **mô tả, danh mục, ảnh** vẫn đồng bộ thành công. Quy tắc này lấy nguyên từ Mục 7.4, không có gì mới ở đây.

**Mức 2 — cùng một người sửa từ nhiều thiết bị** (điện thoại mất mạng, đồng thời sửa trên web, hoặc máy cũ còn đăng nhập), khoản chi vẫn `ACTIVE`. `version` chỉ dùng để ghi an toàn bằng khóa lạc quan khi gửi lên (giữ nguyên Mục 7.4: `WHERE id = ? AND version = ?`), **không** dùng để phân xử ai thắng — vì hai thao tác ngoại tuyến trên hai máy đều xuất phát từ cùng một version lúc mất mạng, nên version sau xung đột chỉ phản ánh máy nào có mạng lại trước, không phản ánh máy nào **sửa sau theo thời gian thực**. Ai thắng được quyết định bởi hai quy tắc:

- **Một bên là xóa → xóa luôn thắng vô điều kiện**, không so thời gian. Khớp với vòng đời khoản chi (Mục 7.3): `DELETED` là trạng thái cuối, không có cạnh nào quay lại `ACTIVE`, nên một thao tác sửa — dù mới hơn — cũng không được phép làm bản ghi đã xóa "sống lại".
- **Cả hai bên đều là sửa → so thời điểm thao tác thực tế**, bên sau thắng. Thời điểm này không lấy thẳng từ đồng hồ máy (dễ lệch giờ giữa các thiết bị), mà được hiệu chỉnh theo giờ máy chủ: mỗi lần gọi API thành công lúc còn mạng, ứng dụng tính `offset = giờ máy chủ − giờ máy` (từ header `Date` có sẵn, không cần API riêng) và lưu lại; timestamp gắn vào một thao tác trong hàng đợi khi offline là `giờ máy + offset` đã lưu gần nhất. Máy chưa từng gọi API nào trước khi offline dùng offset = 0.

Thao tác bị loại (thua ở một trong hai quy tắc trên) **không được âm thầm biến mất khỏi hàng đợi** — phải ghi một dòng vào nhật ký khoản chi ("một thay đổi ngoại tuyến từ thiết bị khác không được áp dụng vì đã có bản mới hơn"), giữ đúng lý do ban đầu của khóa lạc quan (Mục 7.4): âm thầm ghi đè dữ liệu tài chính là mất tiền im lặng, kể cả khi người ghi đè và người bị đè là cùng một người.

### 7.15 Tổng nợ song phương với bạn bè

Màn danh sách bạn bè hiện thêm, cạnh mỗi người bạn, **tổng số tiền đang nợ/được nợ trực tiếp giữa "tôi" và người đó**, cộng dồn qua mọi nhóm chi tiêu chung, kèm nút "Nhắc nợ".

**Đây không phải là phân rã số dư ròng.** QĐ-2 đã chốt số dư ròng là nguồn sự thật duy nhất, không lưu quan hệ nợ theo từng cặp, vì thuật toán tối ưu thanh toán (Mục 6.5) có thể gợi ý một giao dịch giữa hai người vốn không nợ nhau trực tiếp (A nợ B, B nợ C → gợi ý A trả thẳng C). Tổng nợ song phương ở đây là một **view hiển thị riêng, độc lập với số dư nhóm**: chỉ cộng dồn tương tác **trực tiếp** giữa đúng hai người, không suy ra qua bên thứ ba, và không dùng để quyết định ai trả ai trong màn kế hoạch thanh toán của nhóm (màn đó vẫn dùng đúng Mục 6.5 như cũ).

**Công thức**, với `tôi` và một người bạn `X`, cộng dồn qua **mọi nhóm cả hai cùng có mặt, kể cả nhóm đã lưu trữ**. Theo QT-09, một nhóm chỉ được lưu trữ khi mọi số dư *từng thành viên* đã bằng 0, và nhóm đã lưu trữ là chỉ-đọc nên không phát sinh thêm khoản chi hay thanh toán — vì vậy phần đóng góp của một nhóm đã lưu trữ vào công thức dưới đây luôn bằng 0, chỉ còn góp mặt trong `sharedGroups` để người dùng thấy lịch sử chung:

```
nợ_song_phương(tôi, X) = Σ(phần X phải chịu trong khoản chi tôi trả)
                        − Σ(phần tôi phải chịu trong khoản chi X trả)
                        − Σ(SETTLEMENT đã COMPLETED: tôi nhận từ X)
                        + Σ(SETTLEMENT đã COMPLETED: tôi trả cho X)
```

Dương = X đang nợ tôi ("CẦN NHẬN"); âm = tôi đang nợ X ("CẦN TRẢ"). Chỉ tính `SETTLEMENT` đã `COMPLETED` — nhất quán với cách số dư nhóm chỉ đổi khi giao dịch đã xác nhận thật (Mục 6.1); thanh toán còn `PENDING`/`AWAITING_CONFIRMATION` chưa chắc xảy ra nên không được trừ. Không lưu kết quả này ở đâu cả — tính lại mỗi lần gọi API, đúng nguyên tắc "số dư không được lưu trữ" ở Mục 6.1.

**API riêng, không đụng `GET /friends` hiện có.** `GET /friends` phục vụ các luồng chọn bạn bè (thêm vào nhóm...), không hiển thị tiền, giữ nguyên không phân trang. Thêm endpoint mới `GET /friends/debt-summary?cursor=&limit=20`, sắp theo `friendId` (khóa duy nhất, ổn định) chứ không theo `netAmount` — cursor phân trang cần một cột duy nhất để đảm bảo không lặp/không sót bản ghi (Mục 7.11); `netAmount` không duy nhất nên không dùng làm khóa sắp xếp. Tránh N+1 bằng **hai truy vấn tổng hợp riêng** theo từng người bạn (không gộp vào một `JOIN` duy nhất — `expense_shares` và `settlements` đều quan hệ nhiều-1 với cặp `group_id`, gộp chung sẽ nhân chéo và làm `SUM()` sai): một `GROUP BY` trên `expenses`/`expense_shares` join `group_members` hai lần (tôi và bạn trong cùng `group_id`), một `GROUP BY` tương tự trên `settlements` đã `COMPLETED`, rồi cộng hai kết quả theo `friendId` ở tầng service. Trả về mỗi trang danh sách `{ friendId, netAmount, sharedGroups: [{id, name}] }`. Người có `netAmount = 0` không xuất hiện trong danh sách này. Nút "Nhắc nợ" chỉ hiện khi `netAmount > 0` (mình là chủ nợ).

**Ngoại lệ QT-24 (xem Mục 10).** Vì truy vấn này gộp dữ liệu qua nhiều nhóm cho cả một trang bạn bè cùng lúc, kéo từng dòng `expense_share`/`settlement` về tầng service để cộng bằng `BigInt` (như QT-24 yêu cầu cho mọi phép tính tiền khác) sẽ tạo tải I/O lớn không cần thiết. Cột vẫn là `decimal(20,0)` chính xác tuyệt đối, nên `SUM()` ở SQL không gặp rủi ro làm tròn dấu-phẩy-động mà QT-24 thực sự lo ngại. Ngoại lệ này **chỉ áp dụng cho riêng truy vấn hiển thị tổng nợ song phương** — số dư nhóm, chia tiền, và mọi phép tính tiền khác vẫn bắt buộc `BigInt` ở tầng service như cũ.

**Nhắc nợ.** Tái dùng đúng cơ chế đã có ở QT-15 (giới hạn 1 lần/ngày cho mỗi cặp người) — thêm một endpoint `POST /friends/:userId/remind-debt` gọi vào notification dispatcher sẵn có, không thêm bảng hay cơ chế giới hạn tần suất mới.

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
        MOCK["Mock Payment Gateway<br/>(service tự xây, sinh VietQR)"]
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
    API -->|tạo yêu cầu thanh toán| MOCK
    MOCK -->|webhook có ký HMAC| API
    FCM -->|thông báo đẩy| APP
```

### 8.1 Nguyên tắc phân module

Mỗi module là một thư mục độc lập với controller, service và entity riêng. Module giao tiếp với nhau **qua service interface được công khai**, tuyệt đối không truy vấn trực tiếp vào bảng của module khác. Nguyên tắc này giữ cho ranh giới rõ ràng và cho phép tách thành service riêng về sau nếu cần, đồng thời cho phép 5 người làm song song mà không dẫm chân nhau.

Module `expenses` và `settlements` là lõi tài chính, phụ thuộc lẫn nhau chặt chẽ, nên do **cùng một người** phụ trách.

### 8.2 Mock Payment Gateway

Một service NestJS nhỏ, tách riêng, đóng vai trò ngân hàng giả lập:

- Nhận yêu cầu tạo giao dịch từ API chính, trả về mã QR theo chuẩn VietQR chứa mã tham chiếu duy nhất.
- Có giao diện web đơn giản mô phỏng ứng dụng ngân hàng, cho phép người demo bấm "Xác nhận đã chuyển" và **nhập số tiền tùy ý** (để trình diễn cả trường hợp chuyển sai số).
- Gửi webhook về API chính kèm **chữ ký HMAC-SHA256**, **khóa chống trùng** (`idempotency_key`) và **dấu thời gian**.
- Có khả năng gửi lại webhook nhiều lần theo yêu cầu, để chứng minh hệ thống chống xử lý trùng đúng cách.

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

### 9.2 Thanh toán trong hệ thống (VietQR & Webhook)

```mermaid
sequenceDiagram
    participant A as Người nợ (A)
    participant APP as Flutter App
    participant API as NestJS API
    participant GW as Mock Gateway
    participant DB as PostgreSQL

    A->>APP: Chọn "Thanh toán trong hệ thống" (100.000đ cho B)
    APP->>API: POST /groups/:groupId/settlements/gateway-intent
    API->>DB: Tạo SETTLEMENT (PENDING) và PAYMENT_INTENT<br/>kèm mã tham chiếu duy nhất
    API->>GW: Sinh giao dịch VietQR với mã tham chiếu
    GW-->>API: Trả payload & chuỗi mã VietQR
    API-->>APP: Trả thông tin PaymentIntent & mã VietQR
    APP->>A: Hiển thị mã QR VietQR + Nút "⚡ Giả lập thanh toán ngay"

    alt Cách 1: Quét mã chuyển khoản thực tế qua Ngân hàng
        A->>GW: Chuyển tiền ngân hàng
        GW->>API: POST /webhooks/payment<br/>ref, số tiền thực, chữ ký HMAC, idempotency_key, timestamp
    else Cách 2: Bấm nút "⚡ Giả lập thanh toán ngay" trên App
        A->>APP: Bấm nút "⚡ Giả lập thanh toán ngay"
        APP->>API: POST /payments/mock-trigger (gửi payload test)
        API->>GW: Trigger phát sinh Webhook đối soát
        GW->>API: POST /webhooks/payment (ký HMAC)
    end

    API->>API: 1. Kiểm tra chữ ký HMAC-SHA256
    API->>API: 2. Kiểm tra timestamp (chống phát lại)
    API->>API: 3. Kiểm tra idempotency_key đã xử lý chưa

    alt Đã xử lý rồi
        API-->>GW: 200 OK (bỏ qua, không ghi trùng)
    else Chữ ký sai hoặc quá hạn
        API-->>GW: 401 — từ chối, ghi log cảnh báo
    else Hợp lệ và mới
        API->>DB: Cập nhật SETTLEMENT sang COMPLETED<br/>với đúng số tiền thực nhận
        API->>DB: Khóa các EXPENSE liên quan (ACTIVE sang LOCKED)
        API->>DB: Ghi LEDGER_ENTRY
        API-->>GW: 200 OK
        API->>APP: Báo kết quả "Thanh toán thành công 🎉"
    end
```

Ba lớp phòng vệ của webhook — chữ ký, dấu thời gian, khóa chống trùng — là **hạng mục có giá trị kỹ thuật cao nhất** của đồ án. Cần chuẩn bị sẵn kịch bản demo cho cả ba trường hợp: chữ ký sai bị từ chối, webhook lặp lại không ghi trùng, và webhook cũ bị coi là phát lại.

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
| QT-11 | Webhook thiếu chữ ký hợp lệ luôn bị từ chối |
| QT-12 | Webhook trùng khóa chống trùng chỉ được xử lý một lần |
| QT-13 | Thanh toán luôn ghi nhận số tiền thực nhận, không phải số tiền dự kiến |
| QT-14 | Đăng xuất phải thu hồi refresh token phía máy chủ |
| QT-15 | Nhắc nợ giới hạn một lần mỗi ngày cho mỗi cặp người |
| QT-16 | Khoản chi `LOCKED` vẫn cho sửa mô tả, danh mục và ảnh hóa đơn; mọi lần sửa phải vào nhật ký |
| QT-17 | Yêu cầu thanh toán không được vượt quá `min(nợ ròng của người được yêu cầu, phần nhóm đang nợ người yêu cầu)`, kiểm tại lúc tạo |
| QT-18 | Mỗi cặp thành viên trong một nhóm chỉ có tối đa một yêu cầu thanh toán ở trạng thái `PENDING` |
| QT-19 | Cập nhật khoản chi phải kèm số phiên bản đúng, sai phiên bản thì từ chối |
| QT-20 | Chủ nhóm không thể rời nhóm khi chưa chuyển quyền cho thành viên khác |
| QT-22 | Không thể tạo thanh toán khi thiết bị đang ngoại tuyến |
| QT-23 | Thao tác ngoại tuyến gửi lên phải kèm khóa chống trùng để không ghi hai lần |
| QT-24 | Mọi phép tính trên số tiền chỉ được thực hiện ở tầng service bằng `BigInt`; DTO phải từ chối số tiền có phần thập phân trước khi ghi, vì cột `decimal(20, 0)` sẽ làm tròn âm thầm. **Ngoại lệ duy nhất:** truy vấn tổng nợ song phương với bạn bè (Mục 7.15) được `SUM()` ở SQL trên cột `decimal(20, 0)` — không có rủi ro làm tròn dấu-phẩy-động vì đây vẫn là kiểu số thập phân chính xác tuyệt đối, không phải `float`/`double` |
| QT-25 | Mời thành viên, xóa thành viên, rời nhóm, lưu trữ nhóm, bỏ lưu trữ nhóm và chuyển quyền chủ nhóm đều yêu cầu thiết bị đang có mạng; không thao tác nào trong nhóm này được đưa vào hàng đợi ngoại tuyến |

---

## 11. Yêu cầu phi chức năng

| Nhóm | Yêu cầu cụ thể |
| --- | --- |
| **Hiệu năng** | API đọc phản hồi dưới 500ms ở phân vị 95 với nhóm 20 thành viên và 500 khoản chi. Màn hình danh sách khoản chi phân trang. Tính số dư có bộ nhớ đệm Redis, vô hiệu khi có thay đổi |
| **Bảo mật** | Toàn bộ giao tiếp qua HTTPS. Access token 15 phút, refresh token 7 ngày có xoay vòng và thu hồi. Kiểm tra quyền theo nhóm ở mọi endpoint. Webhook ký HMAC-SHA256. Không ghi thông tin nhạy cảm (token, số tài khoản) vào log |
| **Tính sẵn sàng** | Lỗi thông báo hoặc lỗi cổng thanh toán không được làm hỏng chức năng lõi. Worker chết thì job vẫn nằm trong hàng đợi, xử lý lại khi worker sống lại |
| **Khả năng mở rộng** | Ranh giới module rõ ràng cho phép tách service khi cần. Tầng API không lưu trạng thái, nhân bản được |
| **Ghi log** | Log có cấu trúc dạng JSON kèm mã truy vết cho mỗi request. Ghi log riêng cho mọi thao tác tài chính và mọi webhook nhận được |
| **Giám sát** | Endpoint kiểm tra sức khỏe cho API và worker. Theo dõi độ dài hàng đợi và số job thất bại |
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
    Mock gateway và webhook         :m3a, 2026-10-15, 4d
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
- **Yêu cầu thanh toán** làm cùng module thanh toán chứ không tách thành hạng mục riêng: nó chỉ là một `SETTLEMENT` `PENDING` do chủ nợ tạo, cộng một phép kiểm giới hạn ở tầng service.
- **Tìm kiếm, lọc và chuyển quyền chủ nhóm** thuộc Mốc 2 — đây là phần hoàn thiện trải nghiệm, không đụng tới lõi tài chính.
- **Hoạt động ngoại tuyến** thuộc Mốc 3 và chạy **song song** với công việc webhook của backend, do người mobile phụ trách. Nhờ tách đôi như vậy, hai điểm nhấn kỹ thuật của đồ án — một phía backend, một phía mobile — không tranh nhau thời gian.
- **Lưu trữ nhóm và xuất bảng kê** thuộc Mốc 5, là hạng mục cắt được nếu thiếu thời gian mà không ảnh hưởng phần còn lại.

**Phân công 5 người:**

| Vai | Phụ trách |
| --- | --- |
| **BE-1** (nhóm trưởng kỹ thuật) | `auth`, `users`, `friendships`, `groups`, `labels`, `admin` — và **chốt schema chung trong tuần 1** |
| **BE-2** (người vững nhất) | `expenses`, `settlements`, `ledger`, `statistics` — **lõi tài chính** |
| **BE-3** | `payments` + Mock Payment Gateway + `notifications` + worker + scheduler |
| **MB-1** | Ứng dụng: đăng nhập, nhóm, danh sách khoản chi, **màn hình chia tiền** (phức tạp nhất phía giao diện), tìm kiếm và lọc |
| **MB-2** | Ứng dụng: số dư và gợi ý thanh toán, thống kê và biểu đồ, thông báo, QR và deep link, **hoạt động ngoại tuyến** |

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
- Chia theo suất với trọng số không đều → phân bổ đúng tỷ lệ, phần dư về người trả.
- Netting với A→B→C như ví dụ đề bài → đúng **một** giao dịch A→C.
- Netting nhóm 6 người số dư lẫn lộn → số giao dịch **≤ n−1**.
- Netting khi mọi số dư bằng 0 → không sinh giao dịch nào.
- **Thực hiện hết mọi giao dịch do thuật toán gợi ý → số dư của *từng* thành viên bằng 0**, không chỉ tổng bằng 0. Ca này bắt được lỗi sai dấu ở công thức Mục 6.1, thứ mà bất biến "tổng bằng 0" không bao giờ bắt được vì tổng vẫn đúng khi hai số dư phân kỳ đối xứng.
- Chuyển đổi khứ hồi chuỗi → `BigInt` → chuỗi với số tiền lớn hơn `2^53` (ví dụ `"9007199254740993"`) → giá trị không đổi; chạy cùng ca đó qua `number` để làm đối chứng cho thấy vì sao phải dùng `BigInt`.
- Chuỗi không chuẩn hóa (`"007"`, `"1 000"`, `"1e5"`, `"12.5"`, `""`, `"-0"`) → DTO từ chối ngay, không lọt xuống tầng service. Ca `"12.5"` là quan trọng nhất: nếu lọt, cơ sở dữ liệu sẽ làm tròn mà không báo lỗi.
- **Kiểm thử theo thuộc tính (property test):** sinh ngẫu nhiên 1.000 nhóm với khoản chi và cách chia ngẫu nhiên → tổng số dư bằng 0 đúng trong **mọi** trường hợp, không ngoại lệ.

### Tầng 2 — Kiểm thử tích hợp cho luồng có transaction (~15 ca)

- Tạo khoản chi lỗi giữa chừng → transaction rollback sạch, không để lại dữ liệu rác.
- Webhook gửi trùng ba lần → chỉ ghi nhận **một** thanh toán.
- Webhook sai chữ ký → bị từ chối, không thay đổi dữ liệu.
- Webhook có dấu thời gian quá cũ → bị coi là phát lại và từ chối.
- Webhook báo số tiền khác dự kiến → ghi nhận đúng số thực nhận, số dư phản ánh phần còn lại.
- Sửa số tiền của khoản chi đã `LOCKED` → bị từ chối; sửa mô tả của đúng khoản chi đó → được ghi nhận và hiện trong nhật ký.
- Rời nhóm khi số dư khác 0 → bị từ chối.
- Xóa thành viên còn nợ → bị từ chối.
- Đăng xuất rồi dùng lại refresh token cũ → bị từ chối.
- Hai yêu cầu sửa cùng khoản chi với cùng số phiên bản → yêu cầu đến sau bị từ chối.
- Tạo yêu cầu thanh toán khi cả hai người đều có số dư bằng 0 → bị từ chối; sổ không cho phép thanh toán sinh ra nghĩa vụ.
- Tạo yêu cầu thanh toán vượt quá `min(hai số dư)` → bị từ chối, kể cả khi người được yêu cầu đang nợ đủ nhiều.
- Tạo yêu cầu thứ hai cho cùng một cặp khi yêu cầu cũ còn `PENDING` → bị từ chối.
- Chủ nhóm rời nhóm khi chưa chuyển quyền → bị từ chối.
- Gửi lại cùng một thao tác ngoại tuyến hai lần với cùng khóa chống trùng → chỉ ghi một bản ghi.
- Hai transaction ghi cùng một nhóm chạy đồng thời → `revision` được cấp đúng thứ tự commit; khóa khoản chi khi thanh toán hoàn tất cũng làm tăng `revision`; `changes` trả cả khoản chi đã xóa.
- Gửi số tiền có phần thập phân (`"1.5"`) qua API → DTO từ chối; kèm một ca ghi thẳng xuống cơ sở dữ liệu để chứng minh cột `decimal(20, 0)` làm tròn âm thầm, tức lớp chặn ở DTO là bắt buộc chứ không thừa.
- Ghi số tiền âm xuống cột không âm → ràng buộc `CHECK (amount >= 0)` từ chối.
- Thống kê và lọc theo số tiền → kết quả khớp đúng với tổng tính lại bằng `BigInt` ở tầng service.

### Tầng 3 — Kiểm thử thủ công theo kịch bản demo

Bảy kịch bản viết sẵn, chạy lại đầy đủ trước buổi bảo vệ:

1. Nhóm du lịch 4 người, 6 khoản chi với đủ 4 kiểu chia, cân bằng công nợ bằng gợi ý tối ưu.
2. Nhóm ở trọ với chi tiêu định kỳ tiền điện cần xác nhận số tiền.
3. Thanh toán qua webhook thành công, và thanh toán chuyển thiếu tiền.
4. Webhook sai chữ ký và webhook lặp lại — chứng minh phòng vệ hoạt động.
5. Khoản chi đã khóa: sửa **số tiền** bị từ chối, sửa **mô tả** thì được và hiện ngay trong nhật ký; sau đó sửa con số sai bằng một khoản chi bù có mô tả rõ ràng.
6. Nhóm 3 người, A trả 90.000 chia đều nên B và C mỗi người nợ 30.000. **A tạo yêu cầu thanh toán 30.000 tới B** → B nhận thông báo, thấy dòng đó trong kế hoạch, quét QR trả → webhook về → **số dư B về đúng 0**. Thử cho A đòi tiếp B khi B đã hết nợ → bị từ chối kèm giải thích. Kịch bản này chạy qua QĐ-3, phạm vi khóa từng trường, giới hạn của yêu cầu thanh toán, và công thức số dư ở Mục 6.1.
7. **Bật chế độ máy bay**, tạo hai khoản chi, tắt chế độ máy bay và cho cả lớp thấy chúng tự đồng bộ lên máy chủ. Đây là kịch bản gây ấn tượng nhất và cũng đúng trọng tâm môn Lập trình di động.

### Tiêu chí nghiệm thu mỗi mốc

Một mốc chỉ được coi là hoàn thành khi hội đủ ba điều kiện: kiểm thử Tầng 1 và Tầng 2 của mốc đó đều xanh; ứng dụng chạy được trên **thiết bị thật**, không chỉ máy ảo; và có dữ liệu mẫu để demo ngay mà không phải nhập tay.

---

## 14. Rủi ro và biện pháp

| Rủi ro | Mức độ | Biện pháp |
| --- | --- | --- |
| Sai lệch tiền lẻ khi chia | Cao | Số nguyên VND trên cột `decimal` (QĐ-7, Mục 6.6) + tính bằng `BigInt` + quy tắc dồn dư cố định + property test Tầng 1 |
| Cột `decimal(20, 0)` làm tròn âm thầm giá trị thập phân lọt xuống | Trung bình | DTO từ chối mọi số tiền có dấu thập phân (QT-24); ca kiểm thử Tầng 2 dành riêng cho tình huống này; `CHECK (amount >= 0)` chặn phần còn lại |
| Webhook không hoạt động đúng lúc demo | Cao | Đường lui xác nhận thủ công luôn tồn tại; kịch bản demo không phụ thuộc hoàn toàn vào webhook |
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
