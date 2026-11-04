# Thiết kế: Cổng lắng nghe thông báo ngân hàng

**Ngày:** 2026-10-16 · **Trạng thái:** đã duyệt; backend triển khai theo [plan 2026-10-27](../plans/2026-10-27-cong-lang-nghe-backend.md), mobile triển khai theo [plan 2026-10-28](../plans/2026-10-28-cong-lang-nghe-mobile.md)
**Thay thế:** gói G3-1 (Mock Payment Gateway) trong [Đợt 3](../plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md)
**Sửa đổi:** [spec hệ thống](2026-09-01-quan-ly-chi-tieu-nhom-design.md) Mục 2, 7.5, 8.2, 9.2, 10, 13, 14, 15 — *chưa áp dụng, chờ duyệt (xem Mục 8)*

> Mười hai quyết định QĐ-A đến QĐ-L đã chốt. Không còn mục nào để ngỏ.
>
> Một ẩn số còn lại nằm **ngoài tài liệu**: định dạng thông báo thật của MB Bank và VPBank
> NEO, cả chiều tiền vào lẫn tiền ra, vì không ngân hàng nào công bố (Phụ lục A). Đây là
> việc đầu tiên của gói G3-1b, không phải thứ quyết được trên giấy.
>
> **Bản sửa 2026-10-17** có hai thay đổi lớn:
>
> 1. Bổ sung **Mục 9** và **Mục 10** sau khi phát hiện thiết kế gốc ngầm giả định chủ nợ đã
>    bật thông báo ngân hàng mà chưa bao giờ kiểm giả định đó. QĐ-B thay bằng **QĐ-B′**.
> 2. **Bỏ JWT khỏi endpoint nhận sự kiện** để Kotlin tự ký và gửi, không cần Flutter engine
>    sống. Xoá hẳn giới hạn "ứng dụng bị giết thì chờ mở lại". QĐ-F thay bằng **QĐ-F′**,
>    lý do đầy đủ ở Mục 3.3.

---

## Bối cảnh

Spec hệ thống thiết kế luồng thanh toán tự động quanh một **Mock Payment Gateway** — một service NestJS riêng đóng vai ngân hàng giả, có trang web mô phỏng để người demo bấm "Xác nhận đã chuyển", rồi bắn webhook ký HMAC về API chính.

Ý tưởng thay thế: **ngân hàng thật đã báo cho điện thoại rồi, sao còn gõ lại?** Thay vì giả lập, đọc thẳng thông báo biến động số dư thật trên máy chủ nợ, phân tích, và ghi nhận thanh toán. Nguồn ý tưởng: [Your bank already told your phone — why are you typing it again?](https://medium.com/@affansultan901/your-bank-already-told-your-phone-why-are-you-typing-it-again-9481da429a59)

### Vì sao đây là nâng cấp chứ không phải thay thế ngang

| | Mock gateway | Cổng lắng nghe |
|---|---|---|
| Tiền | Giả | **Thật** |
| Thông báo | Tự sinh ra, tự nhận | **Ngân hàng thật gửi** |
| Mã QR | Không cần quét được | **Quét được bằng app ngân hàng thật** |
| Khối lượng | Một service NestJS riêng kèm trang web mô phỏng | Một service Android kèm một module backend |
| Rủi ro demo | Thấp | Cần máy Android thật và tài khoản ngân hàng thật |

---

## Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| QĐ-A | **Thay thế** mock gateway, không chạy song song | Hai đường demo cùng mục đích là lãng phí; đường thật mạnh hơn hẳn |
| QĐ-B′ | Nghe **cả hai vế như hai trục độc lập**: thông báo **tiền ra** trên máy người trả → `AWAITING_CONFIRMATION`; thông báo **tiền vào** trên máy chủ nợ → `COMPLETED` | Thông báo phía người trả không chứng minh được tiền đã đến đúng người, nên không đủ để `COMPLETED`. Nhưng nó thừa đủ để tạo bản ghi chờ xác nhận, và nó tới **sớm hơn nhiều** nên gánh luôn việc phản hồi cho người trả (Mục 9) |
| QĐ-J | Ba kênh nghe **`PUSH` / `SMS` / `EMAIL`**, người dùng tự chọn từng kênh | Chỉ là thêm dòng vào `bank_rules`, không thêm dòng mã nào. Đổi lại phải mở rộng màn công bố cho trung thực (Mục 9.4) |
| QĐ-K *(sửa 2026-10-28, Mục 12.5)* | Hàng đợi **không bao giờ bỏ cuộc**: thử lại có giãn cách (1 phút, nhân đôi, trần 60 phút); sau 10 lần thì **nhắc** người dùng có thể xác nhận thủ công nhưng vẫn tiếp tục thử — **không** báo admin | Máy không gọi được server là việc admin không sửa được. Người sửa được là chính người dùng (Mục 10.1) |
| QĐ-L | Sự kiện parse lỗi **giữ nguyên `rawText`** cho tới khi được giải quyết hoặc tối đa 30 ngày; admin sửa quy tắc rồi **xử lý lại** | Quy tắc xoá `rawText` sau 48 giờ ở Mục 2.4 sẽ xoá mất đúng thứ cần parse lại. Chỉ xoá sự kiện đã xử lý xong (Mục 10.2) |
| QĐ-M | **Không** dùng foreground service, **không** dùng `WorkManager` định kỳ để giữ listener sống | Foreground service bắt ứng dụng không bao giờ được ngủ, trả giá hằng ngày cho một ca hiếm. `WorkManager` bị chính những ROM cần chữa bóp lại. Thứ chữa được là công tắc autostart người dùng tự bật (Mục 3.3) |
| QĐ-N | Sự kiện tiền ra trên máy A **luôn chạy**, không chỉ khi máy B im. Nó đẩy settlement sang `AWAITING_CONFIRMATION` **ngay** để A có phản hồi, rồi trục B hoàn tất sau | Hai máy nghe hai sự kiện ở hai thời điểm khác nhau. Khoảng trễ giữa chúng là lúc A đứng nhìn màn hình không biết gì. "Đang xử lý" và "chờ xác nhận" là **cùng một trạng thái, khác câu chữ theo thời gian trôi** — không thêm trạng thái thứ sáu (Mục 9.1b) |
| QĐ-C | Demo bằng **máy Android thật và app ngân hàng thật**, chuyển khoản nhỏ | Mạnh nhất khi bảo vệ |
| QĐ-D | Whitelist khởi điểm **MB Bank và VPBank NEO**, mở rộng bằng **cấu hình** | Hai ngân hàng nhóm đang dùng; thêm ngân hàng khác không cần sửa mã |
| QĐ-E | **Lọc trên máy, parse ở server** | Lấy tính riêng tư của phương án on-device cộng với khả năng sửa quy tắc tức thì của phương án server |
| QĐ-F′ | Giữ **cả ba lớp phòng vệ**, HMAC dùng **secret theo từng thiết bị**, và endpoint này **không nhận JWT** — chữ ký là danh tính duy nhất | JWT không thêm gì mà HMAC chưa làm, nhưng nó buộc Dart phải sống. Bỏ đi thì Kotlin tự gửi được, và tiền về lúc ứng dụng đã bị giết vẫn ghi nhận ngay (Mục 3.3) |
| QĐ-G | Thêm cột `settlements.actual_amount`, số dư dùng `COALESCE(actual_amount, amount)` | Gỡ mâu thuẫn trong Mục 7.5 spec gốc: yêu cầu giữ bất biến, thực tế ghi bên cạnh (Mục 4.6) |
| QĐ-H | Settlement đã kết thúc thì **không bao giờ đổi trạng thái**, chỉ ghi log và hiện cảnh báo | Không phân biệt được "chuyển thật hai lần" với "thông báo bắn lại". Hỏng ồn ào hơn hỏng im lặng (Mục 6.2) |
| QĐ-I | Chấp nhận 20 ngày công cho 5 gói mới, thay cho 12 ngày của G3-1 và G3-2 cũ | Giá của việc làm thật thay vì giả lập (Mục 8.2) |

### Ghi chú trung thực về vai trò của HMAC

**Nhận định này đã bị đảo một lần, và lần đảo đó đáng ghi lại.**

Bản đầu của tài liệu lập luận: webhook cổ điển cần HMAC vì người gửi là bên thứ ba không có
phiên đăng nhập; ở đây người gửi là ứng dụng của chính chủ nợ và **đã có JWT**, nên HMAC chỉ
còn một công dụng hẹp là thu hồi theo thiết bị. Kết luận khi đó: *JWT làm việc thật, HMAC
phần nhiều là lễ nghi.*

**Nhận định đó ngược.** Người gửi thật sự không phải "ứng dụng của chủ nợ" mà là
`NotificationListenerService` bên Kotlin, thứ chạy cả khi Flutter engine đã chết và **không
với tới được JWT** (Mục 3.3). JWT không những không làm việc thật, nó còn là ràng buộc duy
nhất buộc tầng Dart phải sống — tức là nguồn gốc của giới hạn nặng nhất trong bản đầu.

Sau khi bỏ JWT khỏi endpoint này (QĐ-F′), HMAC là **cơ chế xác thực duy nhất**, và nó đủ:

| Cần gì | Đáp ứng bằng |
|---|---|
| Ai gửi | `listener_devices.device_id` → `user_id` |
| Đúng là máy đó | Chữ ký HMAC bằng device secret |
| Thu hồi khi mất máy | `revoked_at`, độc lập với phiên đăng nhập |
| Secret không lộ qua đường truyền | Chỉ chữ ký đi trên dây, secret thì không |

Những gì HMAC **không** làm, và không nên nói là nó làm:

- Không chống phát lại — đó là việc của `X-Timestamp` và khoá chống trùng (server tự tính từ thân đã ký), hoạt động độc lập với chữ ký.
- Không chống sửa thân yêu cầu nhiều hơn những gì TLS đã làm.

Thứ **thực sự** chặn gian lận vẫn là một dòng kiểm tra quyền sở hữu: `settlement.payeeMemberId`
phải trỏ về đúng chủ của thiết bị đã ký. Thiếu dòng này thì có HMAC cũng vô nghĩa. Có dòng
này thì kẻ gian lận duy nhất còn lại là chủ nợ tự khai đã nhận tiền — mà khai thế là tự thiệt.

---

## Sơ đồ tổng thể

Toàn bộ thiết kế trên một hình. Đọc từ trên xuống theo số thứ tự ⓪ → ⑤. Nét liền là đường
chạy chính; **nét đứt** là nhánh lỗi, đường lui, hoặc cấu hình.

```mermaid
flowchart TB
    subgraph SETUP["⓪ THIẾT LẬP — mỗi người làm một lần"]
        direction LR
        U1["B · Hồ sơ → Tài khoản nhận tiền<br/>chọn ngân hàng, nhập số TK<br/>PUT /users/me/payout-account"]
        U2["A và B · Hồ sơ → Tự động ghi nhận<br/>màn công bố → bật quyền đọc thông báo<br/>→ chọn kênh PUSH / SMS / EMAIL"]
        U3["POST /listener-devices<br/>deviceSecret → Kotlin niêm phong<br/>AES-GCM bằng khoá Android Keystore"]
        U2 --> U3
    end

    subgraph QR["① TẠO MÃ QR"]
        direction LR
        Q1["A bấm 'Thanh toán trong hệ thống'"]
        Q2["POST .../settlements/:id/payment-intent<br/>sinh refCode BTL7K3M4X<br/>+ VietQR thật từ số TK của B"]
        Q1 --> Q2
    end

    SETUP --> QR
    Q2 --> BANK(("🏦 A quét QR bằng app ngân hàng<br/>chuyển 100.000đ<br/>nội dung: BTL7K3M4X"))

    subgraph PA["② Máy A · người trả — TRỤC A"]
        A1["Thông báo TRỪ TIỀN<br/>tới gần như tức thì"]
        A2["Kotlin listener<br/>lọc package → lọc mã BTL<br/>→ ký HMAC → POST"]
        A3[("Hàng đợi Kotlin<br/>tối đa 10 lần")]
        A1 --> A2
        A2 -.->|"mất mạng"| A3
        A3 -.->|"có thông báo mới<br/>hoặc mở app"| A2
    end

    subgraph PB["② Máy B · người nhận — TRỤC B"]
        B1["Thông báo CỘNG TIỀN<br/>tới sau vài giây đến vài phút"]
        B2["Kotlin listener<br/>chạy cả khi app đã bị giết<br/>lọc → ký HMAC → POST"]
        B3[("Hàng đợi Kotlin<br/>tối đa 10 lần")]
        B1 --> B2
        B2 -.->|"mất mạng"| B3
        B3 -.->|"có thông báo mới<br/>hoặc mở app"| B2
    end

    BANK --> A1
    BANK --> B1

    subgraph SV["③ BACKEND · POST /payments/bank-notifications · KHÔNG JWT"]
        L0["Lớp 0 · thiết bị có trong listener_devices<br/>chưa thu hồi → suy ra người dùng"]
        L1["Lớp 1 · HMAC trên timestamp + thân thô<br/>so sánh chống tấn công thời gian"]
        L2["Lớp 2 · timestamp của lần gửi này<br/>lệch không quá 5 phút"]
        L3{"Lớp 3 · idempotency_key<br/>trong webhook_events"}
        PR{"Parse theo bank_rules<br/>khớp pattern nào?"}
        RC["Đối soát · một transaction<br/>SELECT settlement FOR UPDATE<br/>kiểm đúng payer hoặc payee"]
        L0 --> L1 --> L2 --> L3
        L3 -->|"chưa có, hoặc có mà<br/>processed_at còn NULL"| PR
        PR -->|"tiền RA hoặc tiền VÀO"| RC
    end

    A2 --> L0
    B2 --> L0

    L1 -.->|"sai chữ ký"| X401["401 · vẫn ghi webhook_events<br/>làm bằng chứng"]
    L3 -.->|"đã xử lý xong"| X200["200 · bỏ qua, không ghi trùng"]
    PR -.->|"không pattern nào khớp"| X422["422 · giữ nguyên rawText<br/>chờ admin"]

    subgraph ST["④ TRẠNG THÁI SETTLEMENT"]
        S0["PENDING"]
        S1["AWAITING_CONFIRMATION<br/>màn A: 'đang xử lý'<br/>quá 2 phút: 'chờ B xác nhận'"]
        S2["COMPLETED<br/>ghi actual_amount · khoá expense · ghi ledger"]
        S0 -->|"A có nghe"| S1
        S1 -->|"B có nghe"| S2
        S0 -->|"A không nghe,<br/>B có nghe"| S2
    end

    RC -->|"tiền RA khi đang PENDING"| S1
    RC -->|"tiền VÀO"| S2
    RC -.->|"tiền RA tới muộn,<br/>đã COMPLETED"| SIL["PAIRED_DEBIT_EVENT<br/>im lặng, không cảnh báo"]
    RC -.->|"tiền VÀO tới khi<br/>đã kết thúc"| WARN["SETTLEMENT_ALREADY_FINAL<br/>⚠️ cảnh báo trên màn settlement"]

    S2 --> BAL["Số dư nhóm tính lại<br/>COALESCE(actual_amount, amount)"]

    subgraph FB["ĐƯỜNG LUI THỦ CÔNG — nút luôn hiện, không bao giờ ẩn"]
        M0["Không ai nghe · thông báo bị vuốt xoá<br/>· hết 10 lần thử · ROM hãng chặn"]
        M1["A bấm 'Tôi đã thanh toán'"]
        M2["B bấm 'Xác nhận đã nhận'"]
        M0 --> M1
    end

    M1 -.-> S1
    S1 -.->|"B không có listener"| M2
    M2 -.-> S2

    subgraph AD["⑤ ADMIN · cấu hình ngân hàng, không cần build lại"]
        D1["Chế độ hứng mẫu 10 phút<br/>chép nguyên văn thông báo thật"]
        D2["bank_rules<br/>package · kênh · pattern vào và ra · mẫu<br/>6 bước kiểm lúc Lưu"]
        D3["Danh sách sự kiện parse lỗi<br/>sửa pattern → bấm Xử lý lại"]
        D1 --> D2
        D3 --> D2
    end

    X422 -.-> D3
    D2 -.->|"whitelist package xuống máy<br/>pattern cho parser"| PR
    D3 -.->|"chạy lại đúng pipeline"| PR
```

**Đọc sơ đồ trong năm câu:**

1. **⓪** Chủ nợ nhập tài khoản ngân hàng một lần; ai muốn tự động thì bật listener một lần, máy nhận khoá ký.
2. **①** Người trả bấm thanh toán, hệ thống sinh mã QR thật mang mã `BTL7K3M4X` trong nội dung.
3. **②** Chuyển khoản xong, **mỗi máy nhận một thông báo riêng** — A thấy trừ tiền trước, B thấy cộng tiền sau. Kotlin tự ký và gửi, không cần mở app.
4. **③ → ④** Server lọc qua bốn lớp, parse ra số tiền và hướng tiền, rồi đẩy settlement: tiền ra → *chờ xác nhận*, tiền vào → *hoàn tất* và cập nhật số dư.
5. **Nét đứt** là mọi thứ khi có gì đó không chạy: thiếu thông báo thì về nút thủ công, sai định dạng thì admin sửa quy tắc rồi chạy lại. **Không nhánh nào làm mất giao dịch.**

---

## Mục 1 — Kiến trúc và luồng dữ liệu

Thư mục `mock-gateway/` **không được tạo**. Vai trò "ngân hàng báo tiền về" chuyển cho điện thoại của chủ nợ.

> **Mục này mô tả trục B** — sự kiện tiền vào trên máy chủ nợ, thứ hoàn tất settlement.
> Song song với nó có **trục A** — sự kiện tiền ra trên máy người trả, tới sớm hơn và lo
> việc phản hồi cho người trả. Xem **Mục 9**. Đọc Mục 1 một mình sẽ tưởng thông báo của chủ
> nợ là điều kiện bắt buộc; nó không phải.

### Ba thành phần mới

| Thành phần | Sở hữu file | Trách nhiệm duy nhất |
|---|---|---|
| **Listener** | `mobile/android/app/src/main/kotlin/vn/edu/hvnh/group_expense/listener/**` | Đọc thông báo, lọc, **ký HMAC, gửi, xếp hàng, thử lại**. Không biết gì về nghiệp vụ |
| **Giao diện và cài đặt** | `mobile/lib/features/bank_listener/**` | Đăng ký thiết bị, chọn kênh, màn nhật ký, đẩy Kotlin xả hàng đợi khi mở app |
| **Đối soát** | `backend/src/modules/payments/**` | Ba lớp phòng vệ, parse theo `bank_rules`, chuyển settlement sang `COMPLETED` |

> **Kotlin sở hữu trọn đường gửi** (QĐ-F′). Đây là thay đổi lớn so với bản đầu, nơi Dart
> đứng giữa — xem Mục 3.3 để biết vì sao. Hệ quả: **không có bước nào cần Flutter engine
> sống**, nên tiền về lúc ứng dụng đã bị giết vẫn được ghi nhận ngay.

### Luồng đầy đủ

```mermaid
sequenceDiagram
    participant NH as App ngân hàng (máy chủ nợ B)
    participant KT as Kotlin — NotificationListenerService
    participant SP as Kho Kotlin (SharedPreferences, niêm phong bằng khoá Keystore)
    participant API as NestJS /payments
    participant DB as PostgreSQL

    Note over NH: A quét VietQR, chuyển 100.000đ<br/>nội dung "BTL7K3M4X A chuyen tien"
    NH->>KT: Thông báo "TK ...1234 +100,000VND<br/>ND: BTL7K3M4X A chuyen tien"

    KT->>KT: 1. package có thuộc whitelist không
    KT->>KT: 2. có khớp mẫu mã tham chiếu BTL+6 ký tự không
    Note over KT: Không khớp thì VỨT NGAY.<br/>Không lưu, không gửi, không ghi log.

    KT->>SP: đọc deviceId và deviceSecret
    KT->>KT: fingerprint = SHA256(pkg | rawText | postedAt)
    KT->>KT: timestamp = giờ hiện tại (lấy mới mỗi lần gửi)<br/>chữ ký = HmacSHA256(timestamp + "." + thân thô, deviceSecret)
    KT->>API: POST /payments/bank-notifications<br/>X-Device-Id + X-Timestamp + X-Signature<br/>(fingerprint chỉ làm khoá hàng đợi trên máy — server tự tính lại)
    Note over KT,API: KHÔNG có JWT. Danh tính nằm ở chữ ký.<br/>Không cần Flutter engine sống.

    API->>API: Lớp 0 — tra listener_devices, kiểm revoked_at
    API->>API: Lớp 1 — HMAC trên thân thô, so sánh chống tấn công thời gian
    API->>API: Lớp 2 — timestamp lệch quá 5 phút thì coi là phát lại
    API->>API: Lớp 3 — idempotency_key đã có trong webhook_events chưa

    alt Chữ ký sai, thiết bị bị thu hồi, hoặc quá hạn
        API->>DB: Ghi webhook_events làm bằng chứng
        API-->>KT: 401 — từ chối, ghi log cảnh báo
    else Đã xử lý rồi
        API-->>KT: 200 OK (bỏ qua, không ghi trùng)
    else Hợp lệ và mới
        API->>DB: Ghi webhook_events
        API->>DB: Parse rawText theo bank_rules thành refCode và amount
        API->>DB: Tìm payment_intent theo ref_code để ra settlement
        API->>API: Kiểm bên kỳ vọng (payee với tiền vào) có nằm trong các tài khoản gắn vào thiết bị không (Mục 12.2)
        API->>DB: SETTLEMENT sang COMPLETED với đúng số tiền thực nhận
        API->>DB: Khoá các EXPENSE ACTIVE, ghi LEDGER_ENTRY
        API-->>KT: 200 OK
    end

    alt Mất mạng hoặc 5xx
        KT->>SP: xếp vào hàng đợi, tăng attempts
        Note over SP: Thử lại khi có thông báo kế tiếp,<br/>hoặc khi người dùng mở ứng dụng
    end
```

### Hai thay đổi có chủ đích so với spec hệ thống

**1. Đổi tên endpoint** `POST /webhooks/payment` thành `POST /payments/bank-notifications`.

Nó không còn là webhook: không còn bên thứ ba vô danh gõ cửa, mà là ứng dụng đã đăng nhập gửi lên. Giữ cái tên cũ là nói dối ngay trong kiến trúc, và lúc bảo vệ sẽ bị hỏi đúng chỗ đó.

**2. Bộ lọc nằm ở tầng Kotlin, trước khi dữ liệu chạm tới Dart.**

Không phải để tiết kiệm CPU, mà để câu *"thông báo không liên quan chưa bao giờ rời khỏi tiến trình listener"* là một sự thật **kiểm chứng được bằng mã nguồn**, chứ không phải một lời hứa trong báo cáo.

---

## Mục 2 — Dữ liệu

Bốn bảng tham gia. **Hai bảng đã có sẵn migration nhưng chưa dùng tới** — lược đồ cho luồng này gần như đã nằm sẵn trong dự án từ trước.

| Bảng | Trạng thái | Vai trò |
|---|---|---|
| `payment_intents` | ✅ Đã có [migration](../../../backend/src/database/migrations/1757700013000-CreatePaymentIntents.ts) + [migration thu hồi](../../../backend/src/database/migrations/1757700027000-AddPaymentIntentRevocation.ts) | Nối `ref_code` với `settlement`, giữ chuỗi VietQR, cho thu hồi mã cũ để sinh mã mới (Mục 2.3) |
| `webhook_events` | ✅ Đã có [migration](../../../backend/src/database/migrations/1757700014000-CreateWebhookEvents.ts) | Nhật ký thô mọi sự kiện nhận vào, kể cả sự kiện bị từ chối |
| `bank_rules` | 🆕 Mới | Cấu hình ngân hàng: thêm bank không cần sửa mã |
| `listener_devices` | 🆕 Mới | Danh tính thiết bị cho HMAC, thu hồi theo máy |

`settlements` cần **đúng một cột mới**: `actual_amount` (quyết định ở Mục 4.6). Ngoài ra `payment_intents.ref_code` đã là cầu nối, không cần gì thêm.

---

### 2.1 `bank_rules` — cấu hình ngân hàng

#### Chỉ cần đúng một regex mỗi ngân hàng

Nhờ QĐ-E, server chỉ phải moi ra **một con số**. Mã tham chiếu dùng regex cố định chung cho mọi bank. Nên biến thiên giữa các ngân hàng rút lại còn:

| Thứ | Có khác nhau không | Cần một cột không |
|---|---|---|
| Tên package | Có — `com.mbmobile` so với VPBank NEO | ✅ |
| Cách viết số tiền ghi có | Có — `+100,000VND` so với `+100.000 VND` | ✅ |
| Dấu phân cách nghìn | Có, nhưng **xoá sạch `.` `,` khoảng trắng rồi parse số nguyên** là đúng với mọi bank, vì VND không có phần lẻ (Mục 6.6 spec hệ thống) | ❌ |
| Danh sách bỏ qua OTP và quảng cáo | **Không** — tin OTP không chứa mã tham chiếu nên đã bị loại từ trên máy | ❌ |
| Chấm điểm tin cậy | **Không** — xem Phụ lục B | ❌ |

Hướng tiền gộp luôn vào chính regex đó, bắt buộc phải có dấu hiệu ghi có. Lý do ở mục 2.1.5.

#### Lược đồ

```sql
CREATE TABLE bank_rules (
  id                     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code                   varchar(20)  NOT NULL UNIQUE,  -- 'MB_PUSH', 'MB_SMS', 'VPB_PUSH'
  label                  varchar(100) NOT NULL,         -- 'MB Bank (app)'
  channel                varchar(10)  NOT NULL,         -- 'PUSH' | 'SMS' | 'EMAIL'  (QĐ-J)
  package_name           varchar(100) NOT NULL,         -- 'com.mbmobile'
  credit_amount_pattern  text         NOT NULL,         -- tiền VÀO — regex, đúng 1 capture group
  debit_amount_pattern   text,                          -- tiền RA, nullable (QĐ-B′, Mục 9)
  sample_text            text         NOT NULL,         -- mẫu thật tiền vào, kiểm regex lúc lưu
  debit_sample_text      text,                          -- mẫu thật tiền ra, bắt buộc nếu có debit_amount_pattern
  enabled                boolean      NOT NULL DEFAULT true,
  created_at             timestamptz  NOT NULL DEFAULT now(),
  updated_at             timestamptz  NOT NULL DEFAULT now()
);
```

**`package_name` cố ý KHÔNG unique.** Kênh `SMS` của mọi ngân hàng đều đi qua cùng một package (app tin nhắn), nên nhiều dòng dùng chung package là chuyện bình thường. Lúc parse, server thử **lần lượt từng dòng đang bật** của package đó cho tới khi có dòng khớp.

**`debit_amount_pattern` là nullable.** Ngân hàng nào chưa hứng được mẫu thông báo tiền ra thì để trống — dòng đó chỉ phục vụ trục B (Mục 9.1), không phục vụ trục A. Không có gì hỏng, chỉ là người trả dùng ngân hàng đó sẽ không có phản hồi tức thì.

Khuôn y hệt [`share_channels`](../../../backend/src/modules/admin/entities/share-channel.entity.ts) (Mục 7.10): hành vi nằm trong dữ liệu, `code` bất biến sau khi tạo, **không có thao tác xoá** — tắt `enabled` là đủ và tránh xoá nhầm.

#### 2.1.1 Ai đọc cột nào

Đây là chỗ dễ hiểu nhầm nhất: **bảng này được đọc bởi hai bên khác nhau, vào hai thời điểm khác nhau.**

| Cột | Ai đọc | Khi nào |
|---|---|---|
| `package_name` | **Điện thoại** | Lúc mở app, tải về làm whitelist |
| `channel` | **Điện thoại** | Để người dùng tick chọn kênh; chỉ package của kênh được tick mới vào whitelist |
| `credit_amount_pattern`, `debit_amount_pattern` | **Server** | Mỗi lần có thông báo gửi lên |
| `sample_text`, `debit_sample_text` | **Server** | Chỉ lúc admin bấm Lưu, không bao giờ lúc chạy |
| `enabled` | Cả hai | |
| `code`, `label` | Màn quản trị | |

**Regex không bao giờ xuống điện thoại.** Điện thoại chỉ biết đúng một danh sách tên app.

#### 2.1.2 Thời điểm 1 — Thêm một ngân hàng (một lần, bằng tay, không code)

```mermaid
flowchart TD
    A["1· Bật thông báo biến động số dư<br/>trên app ngân hàng"] --> B["2· Tự chuyển 2.000đ cho chính mình<br/>nội dung: BTL7K3M4X test"]
    B --> C["3· Thông báo hiện ra.<br/>Chép nguyên chuỗi"]
    C --> D["4· App → Hồ sơ → Quản trị<br/>→ Cấu hình ngân hàng → Thêm"]
    D --> E["5· Điền code, label, package_name,<br/>dán chuỗi vào sample_text,<br/>gõ credit_amount_pattern"]
    E --> F{"6· Server kiểm bốn bước"}
    F -->|"regex hỏng, không khớp mẫu,<br/>không ra số, mẫu thiếu mã tham chiếu"| G["400 — KHÔNG lưu"]
    G --> E
    F -->|"qua hết"| H["7· Vào DB"]
    H --> I["8· Mọi máy nhận package_name mới<br/>trong whitelist ở lần mở app sau"]
```

Không build lại backend. Không phát hành lại ứng dụng. **Đó là toàn bộ lý do bảng này tồn tại.**

#### 2.1.3 Bốn bước kiểm lúc lưu

`sample_text` là cột quan trọng nhất của bảng. Nó biến "admin thêm ngân hàng mà không sửa code" từ **nguy hiểm** thành **an toàn**. Lúc `POST` và `PATCH`, server kiểm ngay:

1. `credit_amount_pattern` phải là regex hợp lệ và có **đúng một** capture group
2. Chạy thử trên `sample_text` → **phải khớp**
3. Chuỗi bắt được, sau khi xoá `.` `,` khoảng trắng, phải ra **số nguyên dương**
4. `sample_text` phải chứa một mã khớp mẫu tham chiếu ở Phụ lục C
5. Nếu có `debit_amount_pattern` thì **bắt buộc** có `debit_sample_text`, và cặp đó phải qua đúng bốn bước trên
6. **Chéo:** `credit_amount_pattern` **không được khớp** `debit_sample_text`, và ngược lại

Sai bất kỳ bước nào thì trả `400` và không lưu. **Không có cách nào lưu được một quy tắc chết rồi tới lúc có tiền về mới phát hiện.**

Bước 6 là bước quan trọng nhất sau khi có QĐ-B′. Nó chặn đúng tai nạn nguy hiểm nhất của thiết kế này: một `credit_amount_pattern` viết lỏng tay, quên đòi dấu ghi có, sẽ khớp cả thông báo **trừ tiền** — và khi đó máy người **trả** tự hoàn tất settlement cho chính món nợ của mình. Hai dòng kiểm chéo lúc lưu bịt hẳn cửa đó.

Cột này đồng thời là **fixture kiểm thử tự tài liệu hoá**: mỗi dòng trong bảng là một ca test sống, chạy lại được bất cứ lúc nào.

#### 2.1.4 Thời điểm 2 — Có tiền về (mỗi giao dịch, tự động)

Lần theo đúng một chuỗi thật:

```text
TK 0123456789|GD: +2,000VND 16/10/26 14:32|SD: 5,230,000VND|ND: BTL7K3M4X NGUYEN VAN A chuyen tien
```

| Bước | Ở đâu | Đọc gì từ `bank_rules` | Kết quả |
|---|---|---|---|
| 1 | Kotlin | `package_name` | `com.mbmobile` có trong whitelist, đi tiếp |
| 2 | Kotlin | — (regex mã là **hằng số** trong app) | Thấy `BTL7K3M4X`, đi tiếp. Không thấy thì **vứt** |
| 3 | Dart | — | Ký HMAC, gửi **nguyên chuỗi** lên server |
| 4 | Server | — | Ba lớp phòng vệ |
| 5 | Server | **`credit_amount_pattern`** | Tra dòng theo `package_name`, áp regex, bắt được `2,000` |
| 6 | Server | — | Xoá `.` `,` khoảng trắng → `2000` |
| 7 | Server | — | Tìm mã tham chiếu → `BTL7K3M4X` |
| 8 | Server | — | `payment_intents.ref_code = 'BTL7K3M4X'` → ra `settlement` |
| 9 | Server | — | `payeeMemberId` có đúng người gửi không |
| 10 | Server | — | `COMPLETED` với số tiền **2000** |

#### 2.1.5 Vì sao regex bắt buộc phải đòi dấu hiệu ghi có

Trong chuỗi trên có **hai** con số trông giống tiền:

```text
GD: +2,000VND        ← số tiền giao dịch   ✅ cái cần lấy
SD: 5,230,000VND     ← số dư còn lại       ❌ tuyệt đối không được lấy
```

Regex `\+([\d.,]+)\s*VND` chỉ khớp cái có dấu `+`. Bỏ dấu `+` đi thì hệ thống ghi nhận **5.230.000đ** thay vì 2.000đ, và số dư nhóm nát ngay lập tức.

Dấu `+` đồng thời chặn một ca thứ hai: máy của **người trả** cũng cài ứng dụng này và cũng nhìn thấy mã tham chiếu trong thông báo trừ tiền của họ. Thông báo đó là `GD: -2,000VND`, không có `+`, nên regex không khớp và máy người trả không báo nhầm được. Một ký tự làm hai việc.

#### 2.1.6 Dữ liệu seed

> ⚠️ Dòng dưới đây là **giả định, phải thay bằng mẫu thật**. Không ngân hàng nào công bố định dạng (Phụ lục A). Việc đầu tiên của kế hoạch triển khai là bật listener, chuyển 2.000đ, chép lại chuỗi thật.

| code | channel | package_name | credit_amount_pattern | debit_amount_pattern |
|---|---|---|---|---|
| `MB_PUSH` | `PUSH` | `com.mbmobile` | `\+([\d.,]+)\s*VND` | `\-([\d.,]+)\s*VND` |
| `MB_SMS` | `SMS` | `com.google.android.apps.messaging` | *chưa có mẫu* | *chưa có mẫu* |

`sample_text` của dòng `MB_PUSH`:

```text
TK 0123456789|GD: +2,000VND 16/10/26 14:32|SD: 5,230,000VND|ND: BTL7K3M4X NGUYEN VAN A chuyen tien
```

**VPBank NEO chưa seed được** vì chưa biết cả package name lẫn định dạng. Nó vào bảng sau khi hứng được mẫu — và chính điều đó là minh chứng sống cho bảng cấu hình: thêm ngân hàng thứ hai **không cần build lại gì cả**.

Dòng `MB_SMS` cũng chưa seed được, và nó minh hoạ điểm thứ hai: **thêm một kênh cũng chỉ là thêm một dòng.** Không có mã nguồn nào biết tới khái niệm "SMS" ngoài một chuỗi trong cột `channel` để màn cài đặt gom nhóm.

#### 2.1.7 Endpoint

Khuôn y hệt bộ endpoint của `share_channels` (Mục 7.10), dùng lại `AdminGuard` đã có:

```http
GET   /bank-rules/packages               → [{ code, label, channel, packageName }]  người dùng thường, chỉ bank đang bật
GET   /admin/bank-rules                  → mọi dòng kể cả đang tắt, kèm pendingFailures  [AdminGuard]
POST  /admin/bank-rules/dry-run          → nút "Thử ngay": chạy đủ bước kiểm, không lưu  [AdminGuard]
POST  /admin/bank-rules                  → tạo, chạy đủ bước kiểm                         [AdminGuard]
PATCH /admin/bank-rules/:id              → sửa, chạy lại đủ bước kiểm trên bản đã gộp     [AdminGuard]
GET   /admin/bank-rules/:id/failures     → sự kiện chưa parse được, kèm rawText (Mục 10.2) [AdminGuard]
POST  /admin/bank-rules/:id/reprocess    → xử lý lại các sự kiện đó (Mục 10.2)            [AdminGuard]
GET   /settlements/:id/bank-warnings     → { count } cho dòng cảnh báo ở Mục 6.2
```

`GET /bank-rules/packages` trả **danh mục kèm `channel`** (Mục 9.4 cần để máy gom theo kênh), không chứa regex, không chứa gì nhạy cảm. Điện thoại cache trong Hive, làm mới lúc mở app.

#### 2.1.8 Một rủi ro không bịt, và lý do

Admin nhập regex, server chạy regex đó — về lý thuyết là **ReDoS**. Không xây sandbox cho nó, vì:

- Admin xác định qua `ADMIN_EMAILS` (Mục 7.10) nên là vai trò tin cậy. Admin tự treo server mình là tự làm tự chịu.
- Chặn rẻ tiền vẫn có: giới hạn độ dài pattern 500 ký tự, và bước kiểm trên `sample_text` lúc lưu sẽ treo ngay tại chỗ nếu pattern độc — nên nó **không bao giờ vào được DB**.

*Đường nâng cấp* nếu sau này admin không còn là vai trò tin cậy: thay `RegExp` bằng thư viện RE2 (không backtracking). Mã nguồn mang một ghi chú `ponytail:` ngay tại chỗ đó.

---

### 2.2 `listener_devices` — danh tính thiết bị

Phục vụ QĐ-F: HMAC dùng secret **theo từng máy**, thu hồi được độc lập với phiên đăng nhập.

```sql
CREATE TABLE listener_devices (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),  -- chính là device_id
  user_id      uuid         NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  label        varchar(100) NOT NULL,        -- 'Samsung A54' — để người dùng nhận ra máy nào
  created_at   timestamptz  NOT NULL DEFAULT now(),
  last_used_at timestamptz,
  revoked_at   timestamptz
);
```

#### Bảng này KHÔNG lưu secret

HMAC là đối xứng nên server bắt buộc phải có secret — không băm được. Nhưng **không cần lưu** nó:

```text
device_secret = HMAC-SHA256(LISTENER_MASTER_KEY, device_id)
```

- `LISTENER_MASTER_KEY` nằm trong biến môi trường, cùng chỗ với các khoá khác ([config/env.ts](../../../backend/src/config/env.ts)).
- Lúc đăng ký máy, server sinh `device_id`, tính secret, trả về **đúng một lần**.
- Mỗi yêu cầu gửi kèm `X-Device-Id`. Server tính lại secret từ `device_id` rồi xác minh chữ ký.
- Thu hồi: đặt `revoked_at`, mọi yêu cầu từ máy đó bị từ chối ngay.

**Kết quả: rò rỉ toàn bộ cơ sở dữ liệu cũng không lộ một secret nào.** Bảng chỉ chứa định danh và nhãn.

#### Định dạng byte — server và Kotlin phải khớp tuyệt đối

```text
deviceSecret = hex( HMAC-SHA256(key = LISTENER_MASTER_KEY, msg = deviceId) )
chữ ký       = hex( HMAC-SHA256(key = byte UTF-8 của CHUỖI hex deviceSecret,
                                msg = X-Timestamp + "." + thân thô) )
```

Khoá phía máy là byte UTF-8 của chuỗi hex, **không** giải mã hex. Bộ vector cố định để đối chiếu
nằm trong `backend/src/modules/payments/listener-signature.spec.ts` — Kotlin phải ra đúng ba
chuỗi hex ở đó từ cùng đầu vào.

#### Phía máy, secret thuộc về Kotlin

Theo QĐ-F′, **Kotlin là bên ký**, nên Kotlin phải là bên giữ secret:

```text
Đăng ký thiết bị (một lần, lúc người dùng bật tính năng):

  Dart  ──POST /listener-devices──▶  server
  Dart  ◀──{ deviceId, deviceSecret }──  server
  Dart  ──MethodChannel saveRegistration──▶  Kotlin
  Kotlin ──niêm phong AES-GCM bằng khoá Android Keystore──▶ SharedPreferences riêng
                                              │
  Dart không giữ bản sao nào ◀────────────────┘
```

Không dùng `flutter_secure_storage` cho secret này. Nếu Dart giữ thì Kotlin phải đọc ngược
vào nội bộ của plugin — ghép nối giòn và không có hợp đồng nào bảo đảm. Để Kotlin tự ghi
thì quyền sở hữu rõ ràng: **ai ký, người đó giữ khoá.**

Bản đầu định dùng `EncryptedSharedPreferences`; mã thật dùng thẳng Android Keystore
(`SecretBox.kt`: AES-GCM, khoá không bao giờ rời Keystore) vì `androidx.security:security-crypto`
đã bị Google deprecated toàn bộ — xem Mục 11 dòng 1.

#### Endpoint

```http
POST   /listener-devices        { label }  → { deviceId, deviceSecret }   — trả secret DUY NHẤT lần này
GET    /listener-devices                   → danh sách máy của chính mình
DELETE /listener-devices/:id               → thu hồi (đặt revoked_at, không xoá dòng)
```

> **Sửa 2026-10-28 (Mục 12.2):** một máy gắn được **nhiều tài khoản** qua bảng
> `listener_device_users`; `listener_devices.user_id` chỉ còn là người đăng ký đầu tiên. Thêm
> `POST /listener-devices/:id/link`, `DELETE /listener-devices/:id/link`,
> `POST /listener-devices/:id/reissue`. "Của chính mình" nghĩa là "đã gắn tài khoản mình".

Màn Hồ sơ hiển thị danh sách máy đang bật listener kèm `last_used_at`, để người dùng tự thu hồi máy cũ hoặc máy mất.

---

### 2.3 Dùng lại `payment_intents`

| Cột | Dùng vào việc gì ở luồng này |
|---|---|
| `ref_code` varchar(64) UNIQUE **toàn cục** | Mã `BTL` + 6 ký tự. Toàn cục (không chỉ trong các mã còn hiệu lực) để tra ngược được settlement kể cả khi mã đã bị thu hồi — tiền về muộn vẫn đối soát được (ca 5, Mục 6.1) |
| `qr_payload` text | **Chuỗi EMVCo VietQR quét được thật**, dựng từ `users.bank_code` và `users.bank_account_no` của chủ nợ |
| `expires_at` | Hết hạn tự nhiên (15 phút) — khi đó app tự coi mã là không còn hiệu lực |
| `revoked_at` | Thu hồi **chủ động**, khác với hết hạn tự nhiên: app gọi lại intent với `?refresh=true` (nút "Tạo mã mới", xem Mục 4.7) |
| `settlement_id` UNIQUE **chỉ khi còn hiệu lực** | `uq_payment_intents_active ON (settlement_id) WHERE revoked_at IS NULL` — một settlement có thể có nhiều dòng theo thời gian, nhưng tối đa một dòng *đang sống* |

`users` đã có sẵn `bank_code`, `bank_account_no`, `bank_account_name` ([user.entity.ts](../../../backend/src/modules/auth/entities/user.entity.ts)), nên sinh được VietQR thật ngay hôm nay.

> **Thay đổi so với spec:** G3-1 viết *"không cần chuỗi quét được bằng ứng dụng ngân hàng thật (đây là cổng giả)"*. Giờ **bắt buộc quét thật được**, vì tiền là tiền thật.

#### Vì sao `settlement_id` đổi từ UNIQUE vĩnh viễn sang UNIQUE-khi-còn-hiệu-lực

Thiết kế ban đầu khoá mỗi settlement vào **đúng một** `payment_intent`, mãi mãi — gọi lại chỉ trả về y nguyên mã cũ, không có đường sinh mã khác. Vấn đề: chuỗi VietQR **không hết hạn được ở tầng kỹ thuật** — nó không mang gì trỏ về server, app ngân hàng đọc BIN/số tài khoản/số tiền rồi chuyển thẳng qua NAPAS, không hỏi lại hệ thống. `expires_at` chỉ là quy ước nội bộ của app, nên hết hạn mà không có đường tạo mã mới là tự bế tắc.

PostgreSQL không cho partial index dùng điều kiện phụ thuộc thời gian (`WHERE expires_at > now()` không phải biểu thức IMMUTABLE), nên "hiệu lực" phải là một cờ tĩnh — `revoked_at IS NULL` — không phải so sánh thời gian. `expires_at` vẫn giữ nguyên nghĩa hết hạn tự nhiên; `revoked_at` là thu hồi chủ động. Service coi một intent "đã chết" khi **một trong hai** điều kiện đúng (hết hạn hoặc bị thu hồi), và tự thu hồi nó (ghi `revoked_at`) ngay trước khi sinh mã thay thế — xem `PaymentIntentsService.createOrGet` ([payment-intents.service.ts](../../../backend/src/modules/payments/payment-intents.service.ts)).

**Điều KHÔNG đổi:** mã đã thu hồi nếu tiền vẫn về thì **vẫn được đối soát bình thường**, chỉ ghi chú là mã cũ — nhất quán với nguyên tắc đã chốt ở ca 5, Mục 6.1 (tiền thật quan trọng hơn đúng hạn). Thu hồi chỉ tắt *hiển thị* và *đối soát tự động mặc định đang chờ*, không tắt được khả năng chuyển tiền tới tài khoản đó — điều đó nằm ngoài hệ thống hoàn toàn.

### 2.4 Dùng lại `webhook_events`

Migration `ExtendWebhookEvents1757700043000` đổi đúng hai thứ: thêm cột `failure_reason` (Mục 6.2 và 10.2 đếm theo nó), và cho `idempotency_key` nhận NULL. Dòng bị từ chối ở lớp 0–2 không có khoá đáng tin nên để NULL — Postgres cho nhiều NULL trong cột UNIQUE. Nhờ đó chỉ yêu cầu **đã ký đúng** mới chiếm được một khoá: yêu cầu giả mạo mang khoá của giao dịch thật không va UNIQUE, cũng không chiếm chỗ trước được giao dịch thật. Ghi chú trong migration gốc vẫn đúng cho luồng mới:

> *Cố ý **không** có khóa ngoại tới `payment_intents`: bảng này phải ghi được cả những webhook mang chữ ký sai hoặc `ref_code` không tồn tại — đúng ba kịch bản demo bắt buộc.*

| Cột | Nội dung ở luồng này |
|---|---|
| `idempotency_key` UNIQUE, NULL được | `SHA256(pkg + "\|" + rawText + "\|" + postedAt)` do **server tự tính** từ thân đã ký — không đọc header `X-Idempotency-Key`. Ràng buộc UNIQUE **chính là** lớp phòng vệ thứ ba. NULL ở dòng bị từ chối trước lớp 3 |
| `failure_reason` | `DEVICE_REVOKED` · `BAD_SIGNATURE` · `STALE_TIMESTAMP` · `PARSE_FAILED` · `UNKNOWN_REF_CODE` · `NOT_OWNER` · `SETTLEMENT_ALREADY_FINAL` · `PAIRED_DEBIT_EVENT` (ghi chú, không phải lỗi) |
| `raw_payload` jsonb | `{ pkg, rawText, postedAt, deviceId }` |
| `signature` | Chữ ký HMAC nhận được, giữ lại làm bằng chứng kể cả khi sai |
| `ref_code` | Mã trích được, hoặc chuỗi rỗng nếu không trích được |
| `processed_at` | NULL nghĩa là nhận nhưng bị từ chối |

**Giữ nguyên tên bảng** dù endpoint đã đổi tên. `webhook_events` vẫn mô tả đúng bản chất — nhật ký sự kiện do bên ngoài đẩy vào — và đổi tên một bảng chưa có dữ liệu chỉ để làm đẹp là churn vô ích.

#### Quy tắc lưu trữ raw_payload

`raw_payload` chứa **nội dung thông báo ngân hàng thật**, kể cả số dư còn lại. Giữ vĩnh viễn là mâu thuẫn với chính lý lẽ riêng tư của QĐ-E.

**Quy tắc (sửa theo QĐ-L):** xoá trường `rawText` bên trong `raw_payload` của những bản ghi **đã xử lý xong** (`processed_at IS NOT NULL`) sau 48 giờ, giữ lại phần còn lại làm bằng chứng đối soát.

**Bản ghi chưa xử lý được giữ nguyên `rawText`** cho tới khi được giải quyết, tối đa 30 ngày. Lý do: đó chính là những sự kiện mà admin sẽ phải parse lại sau khi sửa quy tắc (Mục 10.2). Xoá chúng sau 48 giờ là xoá đúng thứ duy nhất còn cần tới.

Đánh đổi riêng tư được nêu thẳng: thứ ở lại lâu nhất là thứ đang chờ người xem. Giới hạn 30 ngày là trần cứng, hết hạn thì xoá bất kể đã giải quyết hay chưa.

Dự án **chưa có** `@nestjs/schedule` hay bất kỳ hạ tầng chạy định kỳ nào. Không thêm một dependency lịch biểu chỉ cho một việc này. Thay vào đó: dọn **ngay trong luồng** — mỗi lần nhận một sự kiện mới, trước khi xử lý, chạy một câu `UPDATE` xoá `rawText` của các bản ghi quá 48 giờ. Một câu lệnh, không tiến trình nền, không dependency.

```sql
-- ponytail: dọn trong luồng thay vì cron. Nếu lượng sự kiện lớn tới mức
-- câu UPDATE này làm chậm đường tiền, chuyển sang @nestjs/schedule.
```

---

## Mục 3 — Phía Android và Flutter

### 3.0 Phạm vi file

| File | Mới hay sửa |
|---|---|
| `android/app/src/main/AndroidManifest.xml` | Sửa — khai báo service |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Sửa — gắn kênh, `requestRebind` |
| `android/app/src/main/kotlin/.../listener/BankNotificationListener.kt` | Mới — service + một luồng xử lý |
| `android/app/src/main/kotlin/.../listener/NotificationFilter.kt` | Mới — hàm thuần, test được |
| `android/app/src/main/kotlin/.../listener/EventSigner.kt` | Mới — fingerprint, thân JSON, HMAC; hàm thuần |
| `android/app/src/main/kotlin/.../listener/ListenerEngine.kt` | Mới — hàng đợi, thử lại, xử lý mã trả về; test JVM bằng kho và transport giả |
| `android/app/src/main/kotlin/.../listener/SharedPrefsListenerStore.kt` + `SecretBox.kt` | Mới — kho trên SharedPreferences, phần nhạy cảm niêm phong AES-GCM bằng khoá Android Keystore |
| `android/app/src/main/kotlin/.../listener/HttpEventTransport.kt` | Mới — POST bằng `HttpURLConnection` |
| `android/app/src/main/kotlin/.../listener/ListenerBridge.kt` | Mới — MethodChannel: lưu secret, đặt whitelist, xả hàng đợi, đọc nhật ký |
| `lib/features/bank_listener/**` | Mới — **chỉ** giao diện, cài đặt, nhật ký. Không có đường gửi |

*Không dùng hàng đợi của `lib/core/offline/`* — hàng đợi nằm bên Kotlin, lý do ở Mục 3.5. Chỗ
chạm duy nhất là `offline_shell.dart`: lượt đồng bộ lúc mở app / có mạng lại gọi thêm
`BankListenerSetup.syncOnAppStart()` (làm mới whitelist rồi bảo Kotlin xả hàng), lỗi ở đó bị nuốt
để không làm hỏng lượt đồng bộ chính.

Ngoài `lib/features/bank_listener/**`, phía Dart còn sửa: màn QR (hỏi lại mỗi 3 giây, Mục 9.1b),
màn chi tiết thanh toán (dòng **Thực nhận** theo QĐ-G, cảnh báo Mục 6.2), tab Số dư (nhắc chủ nợ,
Mục 9.5), ô ở màn Hồ sơ, và màn Quản trị → Cấu hình ngân hàng (Mục 5, 10.2).

---

### 3.1 Khai báo service

```xml
<service
    android:name=".listener.BankNotificationListener"
    android:exported="false"
    android:label="Tự động ghi nhận thanh toán"
    android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE">
    <intent-filter>
        <action android:name="android.service.notification.NotificationListenerService"/>
    </intent-filter>
</service>
```

Điểm dễ sai: `BIND_NOTIFICATION_LISTENER_SERVICE` đặt làm thuộc tính `android:permission` **của thẻ `<service>`**, không phải một thẻ `<uses-permission>`. Khai sai chỗ thì hệ thống không bao giờ bind service.

Không thêm quyền `READ_SMS`. Đó là quyền hạn chế, Google duyệt rất ngặt, và không cần: thông báo trong app ngân hàng đã đủ.

---

### 3.2 Chuỗi lọc trong Kotlin

Chạy theo đúng thứ tự này, dừng ở điều kiện đầu tiên không thoả:

| # | Điều kiện | Lý do |
|---|---|---|
| 0 | Chạy cả từ `onNotificationPosted` **và** `onListenerConnected` | Lúc bind lại thì quét toàn bộ thông báo đang hiện, để không mất cái đã lỡ (Mục 3.3) |
| 1 | Bỏ qua `isOngoing` và `FLAG_GROUP_SUMMARY` | Thông báo thường trú và thông báo gộp nhóm không mang nội dung giao dịch |
| 2 | Lấy `EXTRA_BIG_TEXT`, thiếu thì mới lấy `EXTRA_TEXT` | Ngân hàng hay rút gọn `EXTRA_TEXT`, mã tham chiếu nằm ở phần đuôi nên dễ bị cắt mất |
| 3 | `packageName` có trong whitelist | Whitelist lấy từ `GET /bank-rules/packages`, Dart ghi xuống `SharedPreferences` để Kotlin đọc |
| 4 | Văn bản khớp `\b(?:<tiền tố>)[0-9A-HJKMNP-TV-Z]{6}\b` (mặc định tiền tố `BTL`) | **Không khớp thì vứt ngay** — không lưu, không gửi, không ghi log |

Bước 3 và 4 tách thành một hàm thuần trong `NotificationFilter.kt`, không phụ thuộc lớp Android nào, để unit test chạy được trên JVM thường.

**Tiền tố đổi được** *(thêm 2026-11-03)*. Env `REF_CODE_PREFIX` (chữ in hoa A–Z, 2–5 ký tự, mặc định `BTL`) là tiền tố sinh mã mới. Bảng `ref_code_prefixes` giữ **mọi** tiền tố từng dùng — migration gom từ `payment_intents`, server ghi tiền tố hiện tại lúc khởi động, không bao giờ xoá — để QR cũ và tiền về muộn vẫn đối soát được. Server đọc bảng **một lần** lúc khởi động (đổi env thì Render khởi động lại) và giữ trong bộ nhớ. Máy học danh sách qua `GET /bank-rules/ref-code-prefixes` mỗi lần mở app, cùng lúc làm mới whitelist; hỏi lỗi thì Kotlin giữ danh sách đã lưu, chưa từng hỏi được thì dùng `BTL`. Giới hạn: máy chưa mở app kể từ lúc đổi tiền tố chưa biết tiền tố mới, nên thông báo mang mã mới bị vứt ở bước 4 — giao dịch rơi về xác nhận thủ công, không mất tiền.

#### Bỏ bộ khử trùng lặp LRU của bài báo

Bài báo giữ một LRU 200 phần tử các fingerprint để tránh xử lý trùng. **Không cần.** Server tự tính đúng fingerprint `SHA256(pkg | rawText | postedAt)` từ thân đã ký làm `webhook_events.idempotency_key`, cột này đã có ràng buộc `UNIQUE` (Mục 2.4). Phía máy, fingerprint chỉ dùng làm khoá hàng đợi. Gửi trùng thì server trả `200 OK` và bỏ qua.

Bài báo cần LRU vì họ ghi thẳng vào cơ sở dữ liệu trên máy. Ta không ghi, ta gửi đi. Chống trùng đã có ở đúng một chỗ, thêm chỗ thứ hai chỉ là hai nguồn sự thật.

---

### 3.3 Vì sao Kotlin tự gửi, không qua Dart

#### Nền tảng: một app Flutter là hai tầng trong cùng một tiến trình

```text
┌─ Tiến trình vn.edu.hvnh.group_expense ──────────────┐
│                                                      │
│  Tầng Android (Kotlin)      ← Android BIẾT tầng này  │
│  ├─ MainActivity                                     │
│  └─ BankNotificationListener                         │
│                                                      │
│  Tầng Dart (Flutter engine) ← Android KHÔNG biết     │
│  ├─ Riverpod, Dio, Hive, màn hình...                 │
│  └─ toàn bộ logic nghiệp vụ                          │
└──────────────────────────────────────────────────────┘
```

**Flutter engine không tự tồn tại.** Nó là một máy ảo Dart do `MainActivity` tạo ra lúc mở
ứng dụng. Android không biết Dart là gì — với nó, ứng dụng này chỉ gồm mấy class Kotlin
khai trong manifest.

#### Ba trạng thái, không phải hai

```mermaid
flowchart TD
    A["Người dùng mở ứng dụng"] --> B["Đang xem màn hình<br/>Activity sống · engine SỐNG"]
    B -->|"bấm Home,<br/>chuyển app khác"| C["Chạy nền<br/>Activity sống · engine SỐNG"]
    C -->|"quay lại"| B
    B -->|"vuốt khỏi recents"| D["Đã bị giết<br/>Activity huỷ · engine CHẾT"]
    C -->|"vuốt khỏi recents,<br/>hoặc Android thu hồi RAM,<br/>hoặc ROM hãng dọn nền"| D
    D -->|"ngân hàng gửi thông báo"| E["Android TỰ KHỞI ĐỘNG LẠI tiến trình<br/>để bind listener"]
    E --> F["Kotlin CHẠY · engine vẫn CHẾT"]
```

Nút cuối là điểm mấu chốt, và là thứ bản đầu của tài liệu này bỏ sót:

> **Android tự dựng lại tiến trình để giao thông báo cho listener, kể cả khi người dùng
> đã vuốt tắt ứng dụng.** Kotlin luôn chạy. Thứ duy nhất không có là Dart.

Nghĩa là câu hỏi đúng không phải *"làm sao cho Dart sống dậy"* mà là *"vì sao lại cần
Dart ở đây"*.

#### Ba cách, và vì sao bản đầu chọn sai

| | Cách | Chạy khi tiến trình đã bị giết | Giá |
|---|---|---|---|
| **A** | Kotlin tự gửi **kèm JWT** | ✅ | Phải chép sang Kotlin cả tầng xác thực: đọc JWT, phát hiện hết hạn, gọi refresh. **Hai bản logic đường tiền** |
| **B** | Dựng `FlutterEngine` headless | ✅ | Đăng ký Dart entrypoint, bắt tay chờ engine, xếp hàng lúc khởi động. **Isolate nền có bộ nhớ riêng — mở Hive hai nơi là hỏng dữ liệu** |
| **C** | Kotlin ghi ra đĩa, Dart đọc khi mở app | ❌ chờ mở lại | ~30 dòng Kotlin |
| **D** ⭐ | **Kotlin tự gửi, endpoint KHÔNG dùng JWT** | ✅ | ~80 dòng Kotlin, không thư viện mới |

Bản đầu chọn C vì tưởng chỉ có A, B, C. Cách D không hiện ra vì tôi đã **tự áp một ràng
buộc không cần thiết**: bắt endpoint nhận cả JWT lẫn HMAC (QĐ-F gốc). JWT nằm ở tầng Dart
và biết hết hạn — chính nó là thứ buộc Dart phải có mặt.

#### Bỏ JWT khỏi endpoint này thì HMAC gánh đủ

Ghi chú ở đầu tài liệu từng viết rằng HMAC *"phần nhiều là lễ nghi"* — coi JWT làm việc
thật, HMAC là lễ nghi. **Đó là nhận định ngược.** Bỏ JWT ra, HMAC thành thứ gánh toàn bộ,
và nó gánh được:

| Cần gì | `listener_devices` đáp ứng bằng |
|---|---|
| Ai gửi | `device_id` → `user_id` |
| Đúng là máy đó, không phải kẻ mạo danh | Chữ ký HMAC bằng device secret |
| Thu hồi khi mất máy | `revoked_at` |
| Chống phát lại | `X-Timestamp` + khoá chống trùng server tự tính từ thân |

JWT **không thêm gì vào bảng trên**. Nó chỉ thêm một thứ duy nhất: ràng buộc rằng Dart
phải sống.

#### Cách D, cụ thể

Kotlin cần đúng ba công cụ, **không công cụ nào hết hạn, không công cụ nào cần thư viện**:

| Việc | Lớp có sẵn trong Android |
|---|---|
| Băm fingerprint | `MessageDigest.getInstance("SHA-256")` |
| Ký HMAC | `Mac.getInstance("HmacSHA256")` |
| Gửi HTTP | `HttpURLConnection` |

**Ai giữ secret.** Chuyển hẳn cho Kotlin. Lúc đăng ký thiết bị, Dart gọi API lấy secret rồi
đưa sang Kotlin qua `MethodChannel`; Kotlin niêm phong bằng khoá Android Keystore rồi cất vào
kho riêng của nó. Sạch hơn cách cũ — không phải mò vào nội bộ của `flutter_secure_storage`.

**Phân chia trách nhiệm sau khi đổi:**

| Kotlin sở hữu | Dart sở hữu |
|---|---|
| Nhận thông báo, lọc | Màn đăng ký thiết bị |
| Ký HMAC, gửi HTTP | Màn chọn kênh |
| Hàng đợi khi hỏng, thử lại | Màn nhật ký |
| | Gọi Kotlin xả hàng đợi lúc mở app |

Dart **không còn đường gửi riêng**, nên không có chuyện hai bản logic phải khớp nhau. Lượng
mã tổng gần như không đổi — phần ký và gửi **chuyển chỗ** chứ không nhân đôi.

#### Lưới an toàn: quét lại lúc service được bind

Hai tình huống làm lỡ mất một thông báo:

| Khe hở | Vì sao lỡ |
|---|---|
| ROM hãng chặn rebind một lúc rồi mới thả | Trong lúc bị chặn, thông báo tới mà không ai nhận |
| Máy vừa khởi động lại, chưa mở khoá lần nào | Ứng dụng không hỗ trợ Direct Boot nên chưa chạy được, cũng chưa đọc được kho chứa secret, cho tới lần mở khoá đầu |

Cả hai cùng một triệu chứng — **một thông báo đã đến mà ta bỏ lỡ** — nên cùng một cách vá.
Android cho sẵn công cụ:

```kotlin
override fun onListenerConnected() {
    // Chạy mỗi lần service được bind: tiến trình khởi động lại, người dùng
    // mở khoá máy, hoặc ROM thả tiến trình ra sau khi dọn nền.
    // getActiveNotifications() trả về MỌI thông báo còn trong thanh thông báo.
    activeNotifications.forEach { handle(it) }
}
```

`handle()` là đúng chuỗi lọc ở Mục 3.2, và vì khoá hàng đợi là fingerprint nên thông báo đã
xử lý rồi sẽ tự bị loại — không cần cờ "đã quét", không cần so sánh thời gian.

**Giới hạn của lưới này:** chỉ bắt được thông báo **còn hiện trong thanh thông báo**. Người
dùng vuốt xoá nó đi thì mất. Trong thực tế thông báo ngân hàng thường nằm lại khá lâu, nên
lưới bắt được phần lớn.

```kotlin
// ponytail: quét toàn bộ activeNotifications mỗi lần bind, không nhớ
// "đã quét tới đâu". Danh sách thông báo đang hiện hiếm khi quá vài chục cái,
// và bộ lọc mã tham chiếu loại gần hết ngay dòng đầu.
```

#### Hai cách giữ tiến trình sống — đã cân nhắc và LOẠI cả hai

Ca còn lại sau ba lớp trên là **ROM hãng chặn rebind**. Hai phương án kỹ thuật để chống, cả
hai đều bị loại:

| Phương án | Vì sao nghe hợp lý | Vì sao loại |
|---|---|---|
| **Foreground service** giữ tiến trình sống | Nâng độ ưu tiên tiến trình, ROM ngại giết hơn | **Đổi một vấn đề lấy vấn đề khác.** Bắt ứng dụng không bao giờ được ngủ, để phòng một ca phần lớn máy không gặp. Giá trả hằng ngày: một thông báo thường trú không xoá được, 50–100MB RAM thường trú khiến máy yếu giết app khác thay. Android 14+ còn bắt khai `foregroundServiceType`, mà `dataSync` bị Android 15 giới hạn 6 tiếng mỗi ngày — phá thẳng tiền đề "luôn sống" |
| **`WorkManager` định kỳ 15 phút** gọi `requestRebind()` rồi tắt | Nhờ hệ điều hành đánh thức thay vì tự giữ tiến trình. Không có thông báo thường trú | **Thuốc bị chặn cùng chỗ với bệnh.** Đúng những ROM chặn rebind thì cũng bóp `WorkManager`. Thêm một dependency và một worker để chữa một bệnh mà thuốc không tới được chỗ cần |

Cả hai đều **không** biến "gần như luôn chạy" thành "bảo đảm" — MIUI giết được cả foreground
service, và người dùng bấm Force stop thì mọi phương án đều hết.

#### Thứ thật sự chữa được không phải là code

Trên các ROM đó, thứ duy nhất có tác dụng là một công tắc người dùng bật **một lần** trong
cài đặt máy: **Tự khởi động** (autostart) và **không tối ưu pin**. Không dòng mã nào thay
thế được.

Nên đường đúng là **hướng dẫn cho rõ**: màn cài đặt nhận diện hãng máy (`Build.MANUFACTURER`) và
hiện hướng dẫn bằng chữ cho hãng đó (Xiaomi, Oppo/Realme, Vivo, Samsung, còn lại dùng câu chung),
kèm nút mở **màn cài đặt của ứng dụng** — chuẩn Android, máy nào cũng có. Intent mở thẳng màn
autostart riêng từng hãng không chuẩn hoá và không có máy để thử, nên chưa làm (Mục 11 dòng 5).

Và nếu người dùng vẫn không bật: **không mất giao dịch nào**. Trục A hoặc đường thủ công ở
Mục 9 đỡ — có người phải bấm xác nhận, thế thôi.

#### Giới hạn còn lại, nói thẳng

ROM của Xiaomi, Oppo, Vivo, Realme có thể chặn Android rebind listener sau khi dọn nền.
Không có cách nào trong Android bịt được, và nó đã nằm trong phần hướng dẫn ở Mục 3.4.

Khác biệt đáng kể: sau khi đổi sang cách D, đây là **giới hạn của nền tảng**, không còn là
**giới hạn của thiết kế**. Và kể cả khi nó xảy ra, hệ thống vẫn không mất giao dịch — tầng
A hoặc đường thủ công ở Mục 9 đỡ.

```kotlin
// ponytail: HttpURLConnection trần, không thêm OkHttp hay Retrofit.
// Một POST, một header map, không interceptor, không chuyển đổi JSON.
// Nếu sau này Kotlin phải gọi nhiều endpoint thì mới tính tới thư viện.
```

### 3.4 Bật tính năng lần đầu — quyền và màn công bố

Đây là **cánh cửa vào của toàn bộ tính năng**: nút cuối của luồng này là `POST /listener-devices`,
nơi máy nhận `deviceSecret` và đưa sang Kotlin cất (Mục 2.2). Không đi qua luồng này thì Kotlin
không có khoá để ký, và Mục 3.3, 3.5, Mục 4 đều không chạy được.

#### Vì sao quyền này cần cả một luồng riêng

Camera, vị trí, thông báo đẩy — gọi `requestPermissions()`, hiện hộp thoại, xong.
**Notification access không có cơ chế đó.** Không hộp thoại, không callback:

```text
Ném người dùng ra màn hình cài đặt hệ thống
   → họ tự tìm ứng dụng mình trong danh sách
   → họ tự gạt công tắc
   → họ tự bấm Back quay lại
   → ứng dụng KHÔNG được báo gì cả
```

Người dùng hoàn toàn có thể quay lại mà **chưa bật gì**. Không tự kiểm thì ứng dụng tưởng đã
xong, listener không bao giờ chạy, và không ai biết. Đó là lý do luồng dưới đây có một bước
kiểm bắt buộc sau khi quay lại.

Thứ tự bắt buộc, **màn công bố đi trước màn xin quyền**. Sơ đồ dưới gộp cả ba phần của mục
này: luồng bật lần đầu (trái), hai cách quyền có thể rơi rụng **sau đó** mà không ai báo
(phải), và vì sao mất quyền âm thầm vẫn không mất giao dịch — nối sang cơ chế kiểm tra sống
của Mục 9.5.

```mermaid
flowchart TD
    subgraph ON["① Bật lần đầu"]
        A["Hồ sơ → Tự động<br/>ghi nhận thanh toán"] --> B["Màn CÔNG BỐ<br/>đọc gì · làm gì với nó ·<br/>cái gì không bao giờ rời máy"]
        B --> C{"Đồng ý?"}
        C -->|Không| A
        C -->|Có| D["Settings.ACTION_NOTIFICATION_<br/>LISTENER_SETTINGS"]
        D --> E["Người dùng tự gạt công tắc<br/>trong cài đặt hệ thống"]
        E --> F{"Quay lại app<br/>kiểm getEnabledListener<br/>Packages()"}
        F -->|"Chưa bật<br/>(tự bấm Back)"| B
        F -->|Đã bật| G["POST /listener-devices<br/>nhận deviceSecret"]
        G --> H(("Listener đang chạy"))
    end

    subgraph DRIFT["② Có thể rơi rụng SAU KHI đã bật — không ai báo"]
        H -.->|"cài đè APK<br/>(cập nhật, hoặc flutter run lúc dev)"| T1["Android huỷ bind listener<br/>⚠️ quên gọi lại requestRebind()<br/>= chết vĩnh viễn, không lỗi không log"]
        H -.->|"ROM Xiaomi/Oppo/Vivo/Realme<br/>dọn tiến trình nền"| T2["Service bị giết<br/>⚠️ không có cách kỹ thuật nào<br/>chữa được (QĐ-M)"]
        H -.->|"người dùng vào thẳng<br/>cài đặt hệ thống tắt tay"| T3["Tắt ngoài tầm với của app"]
    end

    subgraph CATCH["③ Bắt lại bằng kiểm tra sống, không dựa cờ tự nhớ (Mục 9.5)"]
        T1 --> LIVE
        T2 --> LIVE
        T3 --> LIVE
        LIVE{"Lần sau một trong ba màn<br/>Số dư / QR / Hồ sơ render<br/>→ hỏi lại getEnabledListenerPackages()"}
        LIVE -->|"Vẫn bật"| OK(("Im lặng, không làm phiền"))
        LIVE -->|"Phát hiện đã tắt"| NUDGE["Nhắc đúng lúc, đúng chỗ<br/>(KHÔNG chặn lối vào app)"]
        NUDGE --> B
    end
```

**Đọc theo ba khối:** khối ① chỉ chạy một lần. Khối ② là ba cách quyền tự rơi rụng mà Android
**không có cơ chế báo cho app biết** — đây là lý do câu "đã bật thì yên tâm" sai. Khối ③ là tấm
lưới hứng cả ba: vì ba màn nhắc đều hỏi trạng thái thật mỗi lần render (không tin cờ đã lưu),
quyền mất đi lúc nào cũng lộ ra chậm nhất là ở lần mở màn kế tiếp — và khi lộ ra thì chỉ
**nhắc**, dẫn thẳng về lại màn công bố ở khối ①, không chặn đường dùng app cho việc khác.

#### Vì sao màn công bố phải đi trước

Màn hình cài đặt của Android hiện đúng câu này:

> *"Cho phép [ứng dụng] đọc tất cả thông báo, bao gồm thông tin cá nhân như tên liên hệ và
> nội dung tin nhắn bạn nhận được"*

Người dùng gặp câu đó mà **chưa được giải thích gì** thì bấm từ chối, nhất là với một ứng dụng
dính tới tiền. Màn công bố không phải thủ tục cho đủ — nó là thứ quyết định người dùng có bật
hay không.

Và nó là một **lời hứa mà mã nguồn phải giữ**. Ta nói "chỉ thông báo chứa mã tham chiếu mới
rời khỏi máy" thì bộ lọc Kotlin ở Mục 3.2 phải đúng như vậy, không được nới ra sau này. Trước
hội đồng, đây là câu hỏi gần như chắc chắn bị hỏi.

Nội dung màn công bố phải khớp đúng hành vi thật của mã nguồn:

- Ứng dụng đọc thông báo của **những app ngân hàng trong danh sách**, không phải mọi app.
- Chỉ thông báo **chứa mã tham chiếu của nhóm** mới được gửi đi. Mọi thông báo khác bị bỏ ngay tại chỗ.
- Nội dung thông báo gửi đi **bị xoá sau 48 giờ** (Mục 2.4).
- Tắt bất cứ lúc nào, và thu hồi được từng thiết bị.

#### Hai cái bẫy giết tính năng trong im lặng

- **`requestRebind` sau khi cập nhật ứng dụng.** Android **huỷ bind** listener mỗi lần cài đè
  APK — kể cả mỗi lần chạy `flutter run` lúc phát triển. Không gọi `requestRebind` lúc khởi
  động thì tính năng chết từ lần cài thứ hai: **không lỗi, không log, chỉ là không bao giờ
  nhận thông báo nữa**. Đây là loại lỗi ngốn vài ngày debug nếu không biết trước.
- ROM của Xiaomi, Oppo, Vivo, Realme giết service nền. Màn cài đặt **nhận diện hãng máy** và hiện hướng dẫn bật autostart cùng tắt tối ưu pin cho hãng đó, kèm nút mở màn cài đặt của ứng dụng. Theo QĐ-M, đây là cách chữa duy nhất — không có phương án kỹ thuật nào thay thế, xem Mục 3.3.

---

### 3.5 Hàng đợi khi mất mạng

Hàng đợi nằm **trong Kotlin**, không trong Dart (QĐ-F′). Lý do là hệ quả trực tiếp của Mục
3.3: nếu hàng đợi ở Dart thì sự kiện đến lúc ứng dụng đã bị giết lại phải chờ mở app — đúng
vấn đề mà cách D sinh ra để xoá bỏ.

#### Vì sao không dùng lại `OutboxStore`

Hai lý do, lý do thứ hai mới là lý do quyết định.

**Thứ nhất, sai hình dạng.** [`OutboxStore`](../../../mobile/lib/core/offline/queue/outbox_store.dart) mang hình dạng của khoản chi:

| `OutboxOp` đòi | Sự kiện ngân hàng có không |
|---|---|
| `groupId` bắt buộc | **Không** — máy không biết nhóm nào, phải tra `ref_code` ở server mới ra |
| `preview` chuẩn hoá thành `ExpenseChange` với `status: 'ACTIVE'` | **Không** — không có gì để hiện trong danh sách khoản chi |
| `localId` sinh ngẫu nhiên làm `Idempotency-Key` | **Không** — khoá là fingerprint của thông báo, không được sinh mới |
| `OutboxEditRejected`, dead-letter advice | Không áp dụng — người dùng không sửa được một thông báo ngân hàng |

**Thứ hai, sai tầng.** `OutboxStore` là mã Dart chạy trên Hive. Kotlin không với tới được,
và Hive mở từ hai nơi là hỏng dữ liệu. Hàng đợi này phải nằm ở chỗ Kotlin ghi được **mà
không cần Dart**.

#### Hàng đợi thật sự là gì

Cùng kho mà Kotlin đã dùng để giữ device secret (`SharedPrefsListenerStore.kt`): một mảng JSON,
niêm phong AES-GCM bằng khoá Keystore vì có nội dung thông báo. Mỗi phần tử:

```text
{ fingerprint, pkg, rawText, postedAt, attempts, needsAttention }
fingerprint = SHA256(pkg | rawText | postedAt)
```

**Fingerprint là khoá**: thêm một sự kiện đã có fingerprint trong hàng thì bỏ qua — khử trùng
lặp miễn phí, không cần LRU như bài báo. Toàn bộ logic hàng đợi nằm trong `ListenerEngine.kt`,
chỉ phụ thuộc hai interface (kho, transport) nên test được trên JVM thường.

#### Khi nào xả hàng đợi

```mermaid
flowchart LR
    A["Thông báo mới tới"] --> X["Xả hàng đợi"]
    B["Người dùng mở ứng dụng<br/>Dart gọi MethodChannel flush"] --> X
    X --> C{"Gửi từng cái"}
    C -->|"2xx"| D["Xoá khỏi hàng đợi"]
    C -->|"4xx cuối cùng"| E["Xoá, ghi vào nhật ký"]
    C -->|"5xx hoặc mất mạng"| F["Giữ lại, attempts + 1,<br/>chờ giãn cách trước lần sau"]
    F -->|"attempts = 10"| G["Bật needsAttention để NHẮC,<br/>vẫn tiếp tục thử (Mục 12.5)"]
```

Không có bộ lập lịch, không có `WorkManager`. Hai mốc xả hàng ở trên đã đủ dày: thông báo ngân
hàng kế tiếp sẽ kéo theo cả hàng đợi cũ. Sự kiện đã hỏng thì chờ giãn cách (1 phút, nhân đôi,
trần 60 phút) mới thử lại — giãn cách chỉ quyết định "dịp này có thử không" (Mục 12.5).

#### Xử lý theo mã trả về

| Mã trả về | Làm gì |
|---|---|
| `2xx` | Xoá khỏi hàng đợi |
| `400` thân sai, `404` mã không tồn tại, `409` không đúng chủ thiết bị | Xoá, ghi lý do vào nhật ký. Server đã lo đường lui (Mục 6) |
| `422` không parse được | Xoá. Server đã giữ bản ghi để admin xử lý (Mục 10.2) |
| `401 BAD_SIGNATURE` / `UNKNOWN_DEVICE` | **Giữ lại**, dừng lượt xả, ghi lý do. Lần mở app kế tiếp Dart **tự** cấp lại khoá / đăng ký thiết bị mới rồi xả hàng (Mục 12.4) |
| `401 DEVICE_REVOKED` | **Giữ lại**, dừng lượt xả, ghi lý do. Không tự làm gì — màn cài đặt hiện "Thiết bị đã bị thu hồi" + nút **Đăng ký lại** |
| `401 STALE_TIMESTAMP` | Đọc giờ server từ header `Date`, lưu độ lệch, ký lại và gửi lại **ngay một lần**. Vẫn hỏng thì giữ lại, dừng lượt xả, bật cờ lệch giờ (Mục 12.3) |
| `5xx` hoặc lỗi mạng | Giữ lại, `attempts + 1`, hẹn lần thử sau theo giãn cách, dừng lượt xả. **Không bao giờ bỏ cuộc**; đủ 10 lần thì bật `needsAttention` để nhắc (Mục 12.5) |
| `2xx` với `outcome = DUPLICATE` | Xoá, **không** ghi nhật ký — thường là thông báo bị quét lại lúc bind (Mục 3.3) |

**Trần 10 lần và chuyện xảy ra sau đó** nằm ở Mục 10.1.

#### Dart vẫn đọc được hàng đợi, nhưng chỉ để nhìn

Màn nhật ký ở Mục 3.6 đọc cùng kho qua `MethodChannel` để hiện trạng thái. Nó **không gửi
gì** — chỉ đọc và hiện. Đường gửi có đúng một bản, nằm trong Kotlin.

### 3.6 Màn hình trong ứng dụng

**Hồ sơ → Tự động ghi nhận thanh toán**, một màn duy nhất:

| Khối | Nội dung |
|---|---|
| Trạng thái | Quyền đã bật chưa (hỏi thật mỗi lần mở và mỗi lần app quay lại foreground), thiết bị đã đăng ký chưa, lần cuối thấy thông báo ngân hàng, số sự kiện đang chờ gửi. Kèm cảnh báo khi cần: server từ chối chữ ký (nút **Đăng ký lại**), giờ máy lệch, máy chưa từng thấy thông báo ngân hàng (ca 14b), sự kiện hết 10 lần thử (nút **Bỏ**) |
| **Kênh nghe** | Ba ô tick `PUSH` / `SMS` / `EMAIL`. Mặc định chỉ bật `PUSH`. Chỉ package của kênh được tick mới vào whitelist của Kotlin (QĐ-J, Mục 9.4). Whitelist làm mới mỗi lần mở app, nên ngân hàng admin vừa thêm có hiệu lực không cần phát hành lại |
| Chạy nền | Hướng dẫn theo hãng máy + nút mở cài đặt ứng dụng (Mục 3.3) |
| Thiết bị | Danh sách `listener_devices` của chính mình kèm `last_used_at`, đánh dấu "(máy này)", nút thu hồi |
| Nhật ký | 50 sự kiện gần nhất trên máy này, **chỉ hiện dòng của thanh toán mà tài khoản đang đăng nhập là người trả hoặc người nhận** (Mục 12.2): thời điểm, mã tham chiếu, kết quả bằng câu dễ hiểu. Dòng lỗi chỉ sang đường thủ công bằng chữ — máy không biết mã thuộc thanh toán nào nên không có nút nhảy thẳng (Mục 11 dòng 3, 4) |
| Chế độ hứng mẫu | Chỉ hiện khi `isAdmin` — xem dưới |

#### Chế độ hứng mẫu — giải bài toán con gà và quả trứng

Mục 2.1.2 bước 3 nói "chép nguyên chuỗi thông báo". Nhưng với một ngân hàng **chưa có trong `bank_rules`**, `package_name` chưa nằm trong whitelist, nên bộ lọc bước 3 của Mục 3.2 vứt thông báo đó đi. **Không bao giờ hứng được mẫu để tạo dòng đầu tiên.**

Vòng tròn phụ thuộc: *thêm ngân hàng cần mẫu thật → hứng mẫu thật cần qua whitelist → whitelist chưa có ngân hàng đó vì nó còn chưa được thêm.*

**Ví dụ cụ thể — admin Vy muốn thêm Techcombank, lần đầu chưa có nó trong hệ thống.**

| Không có chế độ hứng mẫu | Có chế độ hứng mẫu |
|---|---|
| Vy chuyển 2.000đ cho chính mình, nội dung `BTL7K3M4X test` | Vy bật công tắc "Hứng mẫu (10 phút)" trước, rồi mới chuyển |
| Thông báo thật tới Kotlin, qua bước 3: `packageName = com.techcombank.bb.app` chưa nằm trong whitelist | Bước 3 tạm **bỏ qua** vì cờ đang bật, đi tiếp |
| **Vứt ngay** — không lưu, không gửi, không log | Bước 4 vẫn chạy bình thường: có mã `BTL7K3M4X` → qua |
| Vy không bao giờ thấy được chuỗi gốc. Ô `sample_text` mãi trống | Thông báo hiện nguyên văn trên màn hình, kèm nút Chép |
| Techcombank không thêm được — kể cả đây là lần đầu tiên | Vy dán thẳng vào `sample_text`, viết `credit_amount_pattern`, Lưu — sáu bước kiểm Mục 2.1.3 chạy, qua thì Techcombank chính thức vào `bank_rules` |

Lối ra: một công tắc **chỉ bỏ qua bước 3**, trong **10 phút**, tự tắt:

- Bước 4 — bắt buộc có mã tham chiếu — **vẫn giữ nguyên**. Lập luận riêng tư không bị thủng: admin phải tự chuyển tiền cho chính mình với nội dung mang mã thì mới hứng được gì. Thử bỏ luôn bước 4 để "test cho nhanh" thì trong 10 phút đó **mọi** thông báo trên máy Vy — tin nhắn lương, OTP, sao kê thẻ — đều lọt qua, vi phạm thẳng lời hứa ở màn công bố Mục 3.4. Giữ bước 4 thì phạm vi hẹp đúng một câu: chỉ hứng được thông báo mà chính admin tạo ra bằng tay.
- Chỉ hiện với tài khoản `isAdmin` (cờ đã có sẵn ở `GET /users/me`, Mục 7.10).
- Kết quả hiện nguyên văn kèm nút chép. Mẫu chỉ nằm trên máy admin (tối đa 20, niêm phong như hàng đợi), **không** gửi lên server; form quản trị có nút **Dán từ mẫu đã hứng** điền thẳng ô `sample_text` và `package_name`.

Khoảng mười dòng mã, và không có nó thì không thêm được ngân hàng nào — kể cả ngân hàng đầu tiên.

---

### 3.7 iOS

**Không có API tương đương.** iOS không cho ứng dụng đọc thông báo của ứng dụng khác, không có đường lui nào trong phạm vi đồ án.

Ứng dụng vẫn biên dịch và chạy trên iOS; mục "Tự động ghi nhận thanh toán" hiển thị một dòng giải thích rằng tính năng chỉ có trên Android, và người dùng iOS đi đường xác nhận hai bước như cũ. Toàn bộ phần parse nằm ở server nên không có mã nào phải viết hai lần.

---

### 3.8 Kiểm thử phía máy

| Lớp | Cách test |
|---|---|
| `NotificationFilter` (Kotlin) | Hàm thuần, unit test JVM. Fixture bắt buộc: một tin OTP **không** được lọt; một thông báo **trừ tiền** có mã vẫn lọt qua bộ lọc máy nhưng bị regex server loại |
| `EventSigner` (Kotlin) | Unit test JVM với **cùng vector cố định** như `listener-signature.spec.ts` của backend — thân JSON, chữ ký, fingerprint khớp từng byte |
| Hàng đợi — `ListenerEngine` (Kotlin) | Unit test JVM với kho và transport giả (12 ca): mất mạng thì giữ, `404`/`409`/`422` thì xoá, `401` thì giữ và dừng, ghi trùng fingerprint không sinh hai bản ghi, hết 10 lần thì `needsAttention`. Test ở Kotlin vì hàng đợi nằm ở Kotlin (Mục 11 dòng 6) |
| Phía Dart | Widget/unit test: cầu `MethodChannel`, đăng ký thiết bị, màn công bố, màn cài đặt, câu nhắc, màn QR hỏi lại, màn quản trị |
| Toàn tuyến | Thủ công trên máy thật — [kịch bản kiểm thử](../plans/2026-10-28-cong-lang-nghe-kich-ban-test.md) |

**Vòng lặp phát triển khi không muốn chuyển tiền thật mỗi lần** — đăng thông báo giả bằng lệnh
hệ thống, và cho admin thêm tạm một quy tắc cho gói của shell (chi tiết trong kịch bản kiểm thử):

```bash
adb shell cmd notification allow_listener vn.edu.hvnh.group_expense/vn.edu.hvnh.group_expense.listener.BankNotificationListener
adb shell cmd notification post -S bigtext -t "MB" t1 "GD: +100,000VND ND: BTL7K3M4X"
adb shell dumpsys notification --noredact     # xem nguyên văn thông báo thật
```

Backend chạy trên máy tính thì Kotlin gửi qua `http://localhost` (cùng `adb reverse tcp:3000
tcp:3000`). Android 9+ chặn HTTP thường theo mặc định
([nguồn](https://developer.android.com/privacy-and-security/security-config)) — `HttpURLConnection`
của Kotlin chịu luật này, Dio phía Dart thì không. Bản **debug** có
`android/app/src/debug/res/xml/network_security_config.xml` mở riêng cho `localhost`, `127.0.0.1`,
`10.0.2.2`; bản release không đổi.

## Mục 4 — Phía backend: ba lớp phòng vệ và đối soát

### 4.1 Phạm vi file

Sở hữu độc quyền `backend/src/modules/payments/**`:

| File | Vai trò |
|---|---|
| `bank-notifications.controller.ts` | Endpoint nhận sự kiện |
| `bank-notification.service.ts` | Ba lớp phòng vệ rồi gọi đối soát |
| `reconciliation.service.ts` | Transaction đối soát |
| `bank-rule-parser.ts` | **Hàm thuần**, không phụ thuộc Nest, test được độc lập |
| `vietqr.ts` | Dựng chuỗi EMVCo, **hàm thuần** |
| `payment-intents.service.ts` | Tạo intent và sinh QR |
| `listener-devices.controller.ts` + `.service.ts` | Đăng ký và thu hồi thiết bị |
| `bank-rules.controller.ts` | `GET /bank-rules/packages` |
| `admin-bank-rules.controller.ts` | CRUD, dùng `AdminGuard` của module admin |
| `entities/*.entity.ts` | Bốn entity cho bốn bảng ở Mục 2 |

Không đụng tới `backend/src/modules/settlements/**` ngoài một lời gọi dịch vụ, và `backend/src/modules/balances/**` ngoài một cột (mục 4.6).

---

### 4.2 Hợp đồng endpoint

```http
POST /payments/bank-notifications                      [@Public() — KHÔNG dùng JwtGuard]
X-Device-Id:       <uuid của listener_devices>
X-Timestamp:       <epoch giây của LẦN GỬI NÀY — lấy mới mỗi lần thử lại>
X-Signature:       <hex của HMAC-SHA256(X-Timestamp + "." + rawBody, deviceSecret)>
X-Idempotency-Key: <tuỳ chọn — server KHÔNG đọc; khoá chống trùng do server tự tính từ thân đã ký>

{ "pkg": "com.mbmobile", "rawText": "...", "postedAt": 1760600000000 }
```

**Không có `Authorization: Bearer`** (QĐ-F′). Đây là endpoint duy nhất trong hệ thống không
dùng JWT, và lý do phải ghi rõ trong mã nguồn để người đọc sau không tưởng là sót:

```ts
// Endpoint này cố ý KHÔNG dùng JwtGuard. Người gửi là NotificationListenerService
// bên Kotlin, chạy cả khi Flutter engine đã chết, nên không với tới được JWT.
// Danh tính do X-Device-Id + chữ ký HMAC đảm nhiệm — xem Mục 3.3 của spec.
```

Người dùng được suy ra từ `listener_devices.user_id`, **không** từ token.

| Mã | Khi nào | Máy làm gì |
|---|---|---|
| `200` | Xử lý xong, **hoặc** đã xử lý rồi nên bỏ qua | Xoá khỏi hàng đợi |
| `401 BAD_SIGNATURE` | Chữ ký sai (thường do `LISTENER_MASTER_KEY` đổi) | Giữ lại; lần mở app kế tiếp **tự xin cấp lại khoá** cho chính thiết bị (Mục 12.4) |
| `401 UNKNOWN_DEVICE` | Server không biết thiết bị này (DB mất dữ liệu, trỏ sang server khác) | Giữ lại; lần mở app kế tiếp **tự đăng ký thiết bị mới** (Mục 12.4) |
| `401 DEVICE_REVOKED` | Thiết bị đã bị **chủ động** thu hồi | Giữ lại; **không** tự làm gì — người dùng phải tự bấm đăng ký lại |
| `401 STALE_TIMESTAMP` | `X-Timestamp` lệch quá 5 phút so với giờ server | Lấy giờ server từ header `Date` của chính phản hồi, lưu độ lệch, ký lại và gửi lại **ngay một lần** (Mục 12.3). Vẫn hỏng thì giữ lại và báo *"Bật giờ tự động"* |
| `404` | Mã tham chiếu không có trong `payment_intents` | Xoá, ghi nhật ký cục bộ |
| `409` | Người gửi không phải người nhận của settlement đó | Xoá, ghi nhật ký cục bộ |
| `422` | Không parse được số tiền, hoặc package không có quy tắc | Xoá, ghi nhật ký cục bộ |

Trả `200` cho trường hợp trùng khoá chứ không phải lỗi — đúng lý do spec Mục 9.2 đã nêu: bên gửi đang thử lại và ta muốn nó dừng thử.

---

### 4.3 Ba lớp phòng vệ, đúng thứ tự này

Thứ tự quan trọng: kiểm chữ ký trước để không tốn công xử lý thân yêu cầu giả mạo.

Toàn bộ mục này dồn vào một sơ đồ: đường yêu cầu đi qua bốn lớp theo đúng thứ tự (trên), và
chi tiết nhánh dễ hiểu lầm nhất của lớp 3 — "có khoá trong bảng" không đồng nghĩa với "đã xử
lý" (dưới). Mỗi lớp mang kèm nhãn **nó thực sự bảo vệ gì** — đối chiếu bảng *Giá trị thật của
từng lớp* ngay sau sơ đồ.

```mermaid
flowchart TD
    REQ(["Yêu cầu tới<br/>POST /payments/bank-notifications"]) --> L0

    subgraph PIPE["① Đường đi qua bốn lớp, đúng thứ tự"]
        L0{"Lớp 0 · Thiết bị<br/>tra listener_devices theo X-Device-Id<br/>🟠 bảo vệ: QUYỀN THU HỒI"}
        L0 -->|"không thấy, hoặc<br/>revoked_at khác NULL"| E401a["401<br/>thiết bị không hợp lệ"]
        L0 -->|"hợp lệ, ra danh sách tài khoản<br/>gắn vào thiết bị (Mục 12.2)"| L1

        L1{"Lớp 1 · Chữ ký<br/>HMAC(X-Timestamp+'.'+rawBody, deviceSecret)<br/>so bằng timingSafeEqual<br/>🔴 bảo vệ: TIỀN"}
        L1 -->|"không khớp"| E401b["401 BAD_SIGNATURE<br/>ghi webhook_events, log cảnh báo"]
        L1 -->|"khớp"| L2

        L2{"Lớp 2 · Dấu thời gian<br/>X-Timestamp lệch quá 5 phút?<br/>⚪ bảo vệ: GẦN NHƯ KHÔNG GÌ<br/>(giữ vì yêu cầu demo đủ 3 lớp)"}
        L2 -->|"lệch quá 5 phút"| E401c["401 STALE_TIMESTAMP<br/>ghi webhook_events"]
        L2 -->|"trong hạn"| L3
    end

    L3 --> ID

    subgraph DEDUP["② Lớp 3 · Khoá chống trùng — 🟡 bảo vệ: SỔ SÁCH, không bảo vệ tiền"]
        ID{"Khoá chống trùng (server tính<br/>từ pkg, rawText, postedAt)<br/>có trong webhook_events chưa?"}
        ID -->|"Chưa có"| INS["INSERT dòng mới<br/>processed_at = NULL"]
        ID -->|"Có, processed_at<br/>KHÁC NULL"| E200a["200 OK<br/>trùng thật, không làm gì"]
        ID -->|"Có, processed_at<br/>CÒN NULL"| RETRY["Chạy lại pipeline trên<br/>CHÍNH dòng đó — không INSERT thêm<br/>(ca ROLLBACK giữa chừng, Mục 10.2)"]
        INS --> PARSE
        RETRY --> PARSE
    end

    PARSE(["→ Mục 4.4 Parse,<br/>rồi Mục 4.5 Đối soát"])
```

| # | Lớp | Chi tiết | Hỏng thì |
|---|---|---|---|
| 0 | Thiết bị | Tra `listener_devices` theo `X-Device-Id`; không thấy → `401`; `revoked_at` khác NULL → `401`. Dòng tìm được cho ra **danh sách tài khoản gắn vào thiết bị** (`listener_device_users`, Mục 12.2) — chưa phải một người; đối soát mới chọn ra đúng tài khoản (Mục 4.5) | `401` |
| 1 | **Chữ ký** | Tính lại `HMAC-SHA256(X-Timestamp + "." + rawBody, HMAC(MASTER_KEY, deviceId))`, so bằng `crypto.timingSafeEqual`. **Timestamp nằm trong phần được ký** | `401 BAD_SIGNATURE`, ghi `webhook_events`, log cảnh báo |
| 2 | **Dấu thời gian** | `X-Timestamp` lệch quá 5 phút so với giờ server thì coi là phát lại | `401 STALE_TIMESTAMP`, ghi `webhook_events` |
| 3 | **Khoá chống trùng** | `INSERT` vào `webhook_events`. Vi phạm `UNIQUE` thì **phải xem `processed_at`**, không được kết luận ngay — xem bảng dưới | `200 OK` chỉ khi đã xử lý xong |

#### Giá trị thật của từng lớp — kẻ gian làm được gì nếu thiếu đúng một lớp

Bốn lớp không bảo vệ cùng một thứ. Xét từng lớp biến mất, ba lớp còn lại vẫn đứng:

| Mất lớp | Kẻ gian làm được gì | Mức độ |
|---|---|---|
| **Chữ ký (1)** | Endpoint này `@Public()`, không JWT (QĐ-F′) — chữ ký là thứ **duy nhất** chứng minh ai gửi. Mất nó, bất kỳ ai cũng POST thẳng được `{ pkg, rawText, postedAt }` với `refCode` dò được, tự khai "đã nhận tiền" hoặc "đã chuyển tiền" **thay người khác** | 🔴 Tối quan trọng |
| **Thiết bị (0)** | Xem mục riêng dưới đây — nút Thu hồi thiết bị mất tác dụng | 🟠 Quan trọng, dễ bị bỏ sót |
| **Khoá chống trùng (3)** | **Không mất tiền** — xem giải thích dưới đây. Chỉ mất sổ sạch và hiệu năng | 🟡 Vận hành |
| **Dấu thời gian (2)** | Gần như không gì, vì lớp 3 và status check ở Mục 4.5 đều không có hạn dùng | ⚪ Gần như trang trí |

**Lớp 0 không chỉ là một bước kiểm — nó là cơ chế duy nhất cho phép thu hồi.** Nhắc lại cách
sinh secret ở Mục 2.2:

```text
device_secret = HMAC(LISTENER_MASTER_KEY, device_id)
```

Đây là hàm **thuần**, suy từ `device_id` và một khoá cố định, **không cần tra DB**. Server
vẫn tính đúng secret và verify đúng chữ ký cho một `device_id` đã bị bấm thu hồi từ lâu, **nếu
không có lớp 0 đọc cột `revoked_at`**. Toàn bộ lời hứa của QĐ-F′ — *"mất điện thoại thì vô
hiệu hoá quyền báo tiền đã về của riêng máy đó"* — chỉ đứng vững nhờ đúng lớp này. Không có
đường mật mã nào khác để vô hiệu hoá một secret đã suy ra được, trừ đổi `LISTENER_MASTER_KEY`
— mà đổi khoá đó bắt **mọi** thiết bị đăng ký lại, không chỉ riêng máy bị mất.

**Lớp 3 bảo vệ sổ sách, không bảo vệ tiền — vì `FOR UPDATE` ở Mục 4.5 đã đủ.** Gửi lại đúng
một sự kiện credit ba lần liên tiếp, không có `UNIQUE` chặn:

```text
lần 1: FOR UPDATE khoá dòng, PENDING → COMPLETED, commit
lần 2: FOR UPDATE chờ, vào được thì status đã COMPLETED
       → status check trong Mục 4.5 chặn, ROLLBACK — không ghi ledger lần hai
lần 3: giống lần 2
```

Mất lớp 3, cái mất thật là: `webhook_events` phình nhiều dòng trùng cho một sự kiện (bẩn log,
không mất tiền); cơ chế Xử lý lại ở Mục 10.2 (tra `processed_at` theo đúng khoá cũ) mất chỗ
bám vì mỗi lần thử lại thành một dòng mới; và tốn CPU parse lại vô ích nếu bị spam.

#### Lớp 2 để làm gì, và ba thứ thời gian không được gộp làm một

**Mục đích:** chặn phát lại — kẻ gian bắt được một yêu cầu hợp lệ rồi gửi lại y nguyên về sau.
Quá 5 phút thì coi là đồ cũ.

**Nói thẳng, không vòng vo: lớp 2 vô dụng về mặt an ninh trong kiến trúc này.** Không phải
"gần thừa" — thử hết mọi cách kẻ gian có thể lợi dụng (gửi lại ngay, gửi lại sau 1 giờ, sửa
nội dung để đổi fingerprint, sửa `X-Timestamp` để né lớp 2) thì ca nào cũng đã bị lớp 1 hoặc
lớp 3 chặn trước khi lớp 2 có việc để làm. Lý do:

- Lớp 3 chặn phát lại y nguyên **vĩnh viễn** — `idempotency_key` là hash của `pkg|rawText|postedAt`,
  không phụ thuộc thời điểm gửi, nên gửi lại sau 1 giờ hay 1 năm vẫn cùng key, vẫn `200`.
- Bước kiểm `settlement.status` trong chính transaction đối soát (phần SQL dưới đây) chặn
  **vĩnh viễn** theo hướng khác: bất kỳ sự kiện nào — fingerprint cũ hay mới — chạm vào một
  settlement đã ở trạng thái cuối đều bị `ROLLBACK`, rơi vào Mục 6.2.
- Từ QĐ-F′, `X-Timestamp` nằm **trong** phần được ký, nên sửa nó để né lớp 2 cũng làm sai
  chữ ký — bị lớp 1 chặn trước khi tới lớp 2.

Hai lớp 3 và status-check tra theo hai khoá khác nhau (fingerprint của request so với
`settlement.id` của nghiệp vụ) nên độc lập với nhau — mất một, còn lớp kia, và **cả hai không
có hạn dùng**. Lớp 2 nằm giữa hai lớp vĩnh viễn đó, bản thân lại chỉ có hạn 5 phút — không có
kịch bản nào nó bắt được mà hai lớp kia chưa bắt từ trước.

**Điều kiện duy nhất khiến nó có giá trị lại:** nếu sau này có người thêm job xoá **cả dòng**
`webhook_events` (không chỉ xoá `rawText` như QĐ-L) sau một thời gian, lớp 3 không còn vĩnh
viễn nữa — lúc đó lớp 2 mới thật sự cứu được ca phát lại sau khi dòng cũ đã bị dọn. Điều kiện
này **chưa xảy ra** trong thiết kế hiện tại.

**Vậy vì sao vẫn giữ nó — không phải vì kỹ thuật.** Spec hệ thống Mục 8.2 gọi đúng ba lớp
phòng vệ là *"hạng mục giá trị kỹ thuật cao nhất của đồ án"* và bắt demo đủ ba kịch bản (sai
chữ ký, gửi lại, phát lại). Bỏ lớp 2 thì mất đúng một trong ba kịch bản bắt buộc trước hội
đồng. Đây là nhượng bộ cho **yêu cầu chấm điểm**, không phải nhu cầu bảo mật thật. Nếu giữ thì
phải làm **đúng**, không thì nó còn tệ hơn là không có:

**Sai cách 1 — không ký timestamp.** Nếu chữ ký chỉ là `HMAC(rawBody)` thì `X-Timestamp` nằm
ngoài phần được ký. Kẻ gian sửa nó thành giờ hiện tại, chữ ký vẫn khớp, lớp 2 bị vượt qua dễ
dàng. Vì vậy chữ ký là `HMAC(timestamp + "." + rawBody)` — sửa timestamp là chữ ký sai ngay ở
lớp 1. Đây cũng là cách Stripe ký webhook.

**Sai cách 2 — giữ nguyên timestamp khi gửi lại.** Hàng đợi Kotlin (Mục 3.5) có thể giữ một sự
kiện hàng giờ. Giữ timestamp của lần gửi đầu thì:

```text
14:00  máy B nhận thông báo cộng tiền, mất mạng → xếp hàng, timestamp = 14:00
15:30  có mạng, gửi lại với timestamp = 14:00
       → lệch 90 phút > 5 phút → 401
       → máy giữ lại, thử nữa vẫn 401 → kẹt mãi → GIAO DỊCH MẤT
```

Gốc của lỗi là **ba thứ thời gian khác nhau bị gộp làm một**:

| Giá trị | Ý nghĩa | Khi gửi lại |
|---|---|---|
| `postedAt` (trong thân) | Lúc ngân hàng báo — **dữ liệu nghiệp vụ** | Giữ nguyên. **Không bao giờ** so với ngưỡng 5 phút |
| Khoá chống trùng | Fingerprint của thông báo, server tự tính từ thân | Giữ nguyên vì thân giữ nguyên — đây mới là thứ chống trùng |
| `X-Timestamp` | Lúc **lần gửi này** được ký | **Lấy giờ mới, ký lại mỗi lần thử** |

Tách như vậy thì sự kiện xếp hàng 3 tiếng vẫn qua lớp 2, vì mỗi lần gửi là một lần ký mới. Kẻ
gian phát lại yêu cầu cũ vẫn bị chặn, vì họ không có secret để ký lại.

> Yêu cầu cũ của mock gateway — *"gửi lại thì dấu thời gian cũng giữ nguyên"* — **không áp
> dụng** ở đây. Nó đúng khi bên gửi là một server luôn có mạng và chỉ gửi lại trong vài giây;
> nó sai khi bên gửi là một chiếc điện thoại có thể mất mạng hàng giờ.

**Ca `401` duy nhất còn lại vì timestamp: giờ trên máy sai** quá 5 phút. Tách mã lỗi
`STALE_TIMESTAMP` khỏi `BAD_SIGNATURE` để máy biết đây không phải lỗi khoá, và báo người dùng
bật giờ tự động thay vì bảo họ đăng ký lại thiết bị.

#### Điểm dễ sai nhất: thân thô

NestJS phân tích JSON trước khi controller chạy, nên lúc tính lại HMAC ta chỉ còn đối tượng đã phân tích. Nối chuỗi lại từ đối tượng ra **bytes khác** và chữ ký **luôn sai**.

Phải bật `rawBody: true` lúc `NestFactory.create`, rồi đọc `request.rawBody` trong guard. Đây là lỗi mà spec Mục 9.2 đã cảnh báo trước và nó vẫn đúng nguyên vẹn ở kiến trúc mới.

#### Lớp 3 dùng chính ràng buộc cơ sở dữ liệu

Không kiểm bằng `SELECT` rồi `INSERT` — hai thao tác đó có khe hở cho hai yêu cầu đồng thời cùng lọt. Dùng thẳng vi phạm `UNIQUE` của `webhook_events.idempotency_key` làm cơ chế: `INSERT` trước, bắt lỗi trùng.

#### Trùng khoá KHÔNG đồng nghĩa với đã xử lý

Dòng `webhook_events` được ghi **trước** và **ngoài** transaction đối soát ở Mục 4.5 — cố ý,
vì bằng chứng phải sống sót kể cả khi đối soát thất bại. Hệ quả là có đường hỏng sau:

```text
1. INSERT webhook_events thành công, processed_at = NULL      ← đã commit
2. Transaction 4.5 chạy → lỗi cơ sở dữ liệu → ROLLBACK
3. Máy thử lại cùng fingerprint
4. Nếu lớp 3 chỉ hỏi "khoá có tồn tại không" → trả 200
5. Máy xoá khỏi hàng đợi

→ Giao dịch biến mất trong im lặng: được ghi nhận là đã xử lý
   trong khi chưa có gì xảy ra.
```

Nên lớp 3 phải hỏi *"đã **xử lý xong** chưa"*, không phải *"khoá có tồn tại không"*:

| Trạng thái trong `webhook_events` | Làm gì |
|---|---|
| Chưa có khoá | `INSERT`, chạy tiếp pipeline |
| Có khoá, `processed_at` **khác NULL** | `200`, bỏ qua thật — đây mới là trùng lặp đúng nghĩa |
| Có khoá, `processed_at` **NULL** | **Chạy lại pipeline** trên chính dòng đó, không `INSERT` thêm |

Hàng thứ ba trùng khít với nút **Xử lý lại** của admin ở Mục 10.2: cùng một tình huống *"sự
kiện đã ghi nhưng chưa xử lý được"*, nên dùng chung một đường mã. Admin bấm Xử lý lại chẳng
qua là kích hoạt thủ công đúng nhánh mà việc thử lại tự động vẫn đi.

---

### 4.4 Parse — một hàm thuần

```text
parseBankNotification(rawText: string, rule: BankRule)
  → { refCode: string, amount: bigint } | ParseFailure
```

1. Tra `bank_rules` theo `pkg`, `enabled = true`. Không có dòng nào → `422`.
2. Áp `credit_amount_pattern`, lấy capture group duy nhất.
3. Xoá `.` `,` khoảng trắng khỏi chuỗi bắt được, parse thành `bigint`. Không ra số dương → `422`.
4. Tìm `\bBTL[0-9A-HJKMNP-TV-Z]{6}\b` trong `rawText` (hằng `REFERENCE_CODE_PATTERN`). Không thấy → `422`.

Hàm không chạm cơ sở dữ liệu, không chạm Nest, nhận quy tắc làm tham số. Mọi dòng trong `bank_rules` là một ca test sẵn có nhờ cột `sample_text` (Mục 2.1.3).

---

### 4.5 Đối soát — một transaction duy nhất

Mục này giải quyết ba vấn đề tách biệt.

**Một — khớp sự kiện vào đúng nghĩa vụ.** Parse ở 4.4 chỉ cho ra `{ refCode, amount }`, hai
giá trị trần chưa dính tới ai. Đối soát là bước biến chúng thành *"A trả B 2.000đ trong nhóm
X"*: `ref_code` → `payment_intents` → `settlement` → payer, payee, group.

**Hai — bốn lệnh ghi phải cùng sống cùng chết.**

| Nếu chỉ chạy được một phần | Hậu quả |
|---|---|
| Settlement `COMPLETED` nhưng expenses chưa `LOCKED` | Thanh toán xong mà khoản chi vẫn sửa được, số dư trôi khỏi con số vừa thanh toán — phá QĐ-3 của spec hệ thống |
| Settlement `COMPLETED` nhưng chưa ghi ledger | Nhật ký nhóm thủng một lỗ. Mục 7.8 quy định nhật ký **chỉ thêm, không sửa, không xoá** — thủng rồi không vá được |

**Ba — `FOR UPDATE` chặn ghi trùng khi có hai việc chạm cùng lúc.** Những cặp có thật:

- Sự kiện tiền vào từ máy B **và** B đang bấm "Xác nhận đã nhận"
- Sự kiện tiền ra của A **và** sự kiện tiền vào của B tới sát nhau
- Một sự kiện **và** bản thử lại của chính nó

Không khoá dòng thì hai transaction cùng đọc `status = PENDING`, **cả hai** kết luận được phép
hoàn tất, **cả hai** cùng ghi: hai dòng ledger cho một lần chuyển tiền, `actual_amount` ghi hai
lần, nhật ký nhóm hiện hai lần thanh toán. Khoá rồi thì cái thứ hai đứng chờ, vào được thì
thấy `COMPLETED` và đi theo Mục 6.2.

Kiểm quyền sở hữu cũng phải nằm **trong** khoá — kiểm ngoài thì giữa lúc kiểm và lúc ghi,
trạng thái đã kịp đổi.

```sql
BEGIN
  SELECT * FROM payment_intents WHERE ref_code = $1
    → không thấy: ROLLBACK, 404

  SELECT * FROM settlements WHERE id = intent.settlement_id FOR UPDATE
    → khoá dòng: chặn ca webhook và nút "Xác nhận đã nhận" chạy cùng lúc

  settlement.payeeMemberId phải trỏ về người gửi yêu cầu
    → không khớp: ROLLBACK, 409, log cảnh báo

  settlement.status phải là PENDING hoặc AWAITING_CONFIRMATION
    → trạng thái cuối: xem Mục 6

  UPDATE settlements SET status='COMPLETED', actual_amount=$2, confirmed_at=now()
  UPDATE expenses SET status='LOCKED' WHERE group_id=$3 AND status='ACTIVE'
  INSERT INTO ledger_entries (...)
  UPDATE webhook_events SET processed_at=now() WHERE idempotency_key=$4
COMMIT
```

`FOR UPDATE` là thứ giữ cho bất biến ở Mục 6.2 không bị phá khi hai đường ghi nhận chạy đồng thời.

**Mã thật (`ReconciliationService.reconcile`) khác SQL minh hoạ ở hai chỗ:**

- **Khoá dòng sự kiện trước, rồi mới khoá settlement.** Máy gửi lại và nút Xử lý lại cùng chạm một sự kiện thì một cái đợi, vào sau thấy `processed_at` đã có và dừng. Thứ tự khoá cố định nên không thể deadlock với nhau.
- **Nhật ký nhóm ghi sau commit**, qua `LedgerService.appendAfterCommit` — cơ chế đã có của `SettlementsService`. Rollback thì nhật ký cũng không được ghi, nên bất biến "không thủng lỗ" vẫn giữ.

---

### 4.6 Số tiền thực nhận — gỡ một mâu thuẫn trong spec gốc

Mục 7.5 của spec hệ thống nói **hai điều không thể cùng đúng**:

> *"Bản ghi là bất biến. Số tiền cố định tại thời điểm tạo và **không bao giờ được cập nhật**."*
>
> *"Hệ thống luôn ghi nhận **đúng số tiền thực nhận** từ webhook, không giả định người dùng chuyển đúng."*

Và [`balances.service.ts`](../../../backend/src/modules/balances/balances.service.ts) tính số dư từ `settlements.amount` của các dòng `COMPLETED`. Nên khi A yêu cầu 100.000 mà chuyển về 95.000, phải quyết định dứt khoát con số nào vào số dư.

| Phương án | Việc phải làm | Đánh đổi |
|---|---|---|
| **(a)** Ghi đè `settlements.amount` bằng số thực nhận | Không đụng module balances | Phá tính bất biến theo đúng nghĩa đen của nó. Mất dấu "đã yêu cầu bao nhiêu" |
| **(b)** Thêm cột `actual_amount` nullable, số dư dùng `COALESCE(actual_amount, amount)` ⭐ | Một migration, một cột trong `SettlementBalanceViewEntity`, một dòng trong `balances.service.ts` | Đụng vào module do người khác sở hữu |

**✅ Đã chốt: phương án (b).** Yêu cầu giữ nguyên bất biến, thực tế được ghi bên cạnh, và giao diện hiển thị được *"yêu cầu 100.000 · nhận 95.000"* — thứ mà phương án (a) xoá mất vĩnh viễn. Chi phí là một cột và một dòng `COALESCE`.

Việc phải làm, ghi rõ vì nó đụng module của người khác:

```sql
ALTER TABLE settlements ADD COLUMN actual_amount decimal(20,0);
```

- `SettlementBalanceViewEntity` thêm `actualAmount: string | null`
- `balances.service.ts` đổi chỗ đọc `s.amount` thành `s.actualAmount ?? s.amount`
- `actual_amount` chỉ được ghi **một lần**, lúc chuyển sang `COMPLETED`. Không bao giờ sửa lại.
- Thanh toán thủ công (không qua ngân hàng) để `actual_amount` NULL — `COALESCE` tự rơi về `amount`, nên luồng cũ không đổi hành vi.

---

### 4.7 Sinh VietQR quét thật được

```http
POST /groups/:groupId/settlements/:id/payment-intent
  → { refCode, qrPayload, expiresAt }
```

1. Sinh `refCode` = `BTL` + 6 ký tự Crockford Base32 từ `crypto.randomBytes`, lặp lại nếu đụng `UNIQUE`.
2. Đọc `bank_code`, `bank_account_no` của **người nhận** từ `users`.
3. Dựng chuỗi EMVCo với **mã BIN ngân hàng thật**, đặt `refCode` vào trường nội dung chuyển khoản, **ở vị trí đầu tiên** (Phụ lục C: ngân hàng cắt đuôi chứ không cắt đầu).
4. Lưu `payment_intents`, trả `qrPayload` cho ứng dụng vẽ bằng `qr_flutter` (đã là dependency sẵn có).

**Khác với spec:** G3-1 cho phép chuỗi không quét được vì là cổng giả. Giờ **bắt buộc quét được bằng app ngân hàng thật** — đây là điều kiện sống còn của cả kiến trúc, và là ca kiểm thử thủ công đầu tiên phải chạy.

Người nhận chưa điền tài khoản ngân hàng → không cho tạo intent, hiện thông báo dẫn sang màn Hồ sơ.

#### Thu hồi mã cũ khi tạo mã mới

```http
POST /groups/:groupId/settlements/:id/payment-intent?refresh=true
  → thu hồi intent đang hiệu lực (nếu có), sinh intent mới, trả về intent mới
```

Không có `?refresh`: idempotent như cũ — còn intent hiệu lực (`revokedAt IS NULL` và chưa quá `expiresAt`) thì trả lại y nguyên, không sinh gì mới. Có `?refresh=true` hoặc intent đã quá `expiresAt`: thu hồi intent cũ (`UPDATE ... SET revoked_at = now()`) rồi sinh intent mới, trong cùng method `createOrGet`.

App gọi `?refresh=true` ở hai chỗ: người dùng bấm **"Tạo mã mới"** trên màn QR (có hộp thoại xác nhận — tránh thu hồi nhầm một mã đang dùng), và tự động khi màn QR phát hiện mã hiện tại đã quá `expiresAt`.

Hai yêu cầu `refresh` chạy đồng thời cho cùng settlement tự chặn nhau bằng `uq_payment_intents_active`: một thắng, một đụng `23505` và được trả về đúng dòng của người thắng — cùng cơ chế với đua tạo mã lần đầu (Mục 4.7 gốc, `isUniqueViolation`).

#### Nguồn mã BIN — đã chốt

Bước 3 cần mã BIN 6 số của Napas, khác với `users.bank_code` (chuỗi viết tắt). Nguồn:
**API công khai `https://api.vietqr.io/v2/banks`**, không cần khoá.

| Quyết định | Lý do |
|---|---|
| Lưu thành **hằng số trong mã nguồn** (`VIETQR_BANKS`), không gọi API lúc chạy | Danh sách gần như bất biến, còn sinh QR là **đường tiền** — không treo nó vào một dịch vụ bên thứ ba có thể sập hoặc đổi hợp đồng |
| Chỉ giữ ngân hàng có `transferSupported: 1` | 48 trong 76 ngân hàng; số còn lại không nhận chuyển khoản tới số tài khoản bằng VietQR |
| Dùng **mã `code` chính thức của VietQR**, không tự đặt | Khớp với cả hệ sinh thái; sau này cần logo (`api.vietqr.io/img/<code>.png`) hay đối chiếu thì không phải dịch qua lại |
| Cập nhật bằng lệnh có review: `npm run banks:check` / `banks:update` | Không ai phải gõ tay 48 dòng, và mỗi lần đổi đều đi qua code review như mọi thay đổi mã nguồn khác |

**Một cái bẫy mã chính thức bày ra:** ba mã có chữ thường — `momo`, `KBank`, `Ubank`. DTO
`UpsertPayoutAccountDto` ban đầu `toUpperCase()` giá trị trước khi kiểm, nên người dùng chọn
đúng MoMo vẫn nhận `400`. Đã bỏ phép viết hoa đó: giá trị đến từ bộ chọn trên app chứ không do
người gõ tay, nên phải khớp **đúng chữ hoa chữ thường** với `GET /users/banks`.

---

## Mục 5 — Quản trị `bank_rules`

Lược đồ, bốn bước kiểm và endpoint đã viết ở Mục 2.1. Phần này chỉ nói giao diện.

**Màn Hồ sơ → Quản trị → Cấu hình ngân hàng**, lát cắt thứ hai của ô *"Cấu hình hệ thống"* mà Mục 7.10 để ngỏ. Dùng lại nguyên khuôn màn Kênh chia sẻ đã có.

| Thành phần | Hành vi |
|---|---|
| Danh sách | Mọi dòng kể cả đang tắt, hiện `code`, `label`, `package_name`, trạng thái |
| Thêm và Sửa | `code` chỉ nhập được lúc tạo, sau đó khoá. Không có nút Xoá — chỉ tắt `enabled` |
| Ô `sample_text` | Nhiều dòng, có nút **Dán từ chế độ hứng mẫu** (Mục 3.6) |
| Nút **Thử ngay** | Chạy bốn bước kiểm ở client gọi lên server, hiện số tiền bắt được **trước khi** bấm Lưu |

Nút Thử ngay là thứ làm màn này dùng được: admin thấy ngay `credit_amount_pattern` của mình bắt ra `2000` hay bắt nhầm `5230000`, chứ không phải đợi có tiền về mới biết.

---

## Mục 6 — Ca biên và đường lui

### 6.1 Bảng đầy đủ

| # | Tình huống | Xử lý | Vì sao |
|---|---|---|---|
| 1 | Văn bản không chứa mã tham chiếu | Máy **vứt ngay**, không gửi | Lọc tầng Kotlin, Mục 3.2 |
| 2 | Package không còn quy tắc (admin vừa tắt, máy còn cache) | `422`, ghi `webhook_events` | Cache whitelist trên máy có độ trễ, chấp nhận được |
| 3 | Mã đúng định dạng nhưng không có trong `payment_intents` | `404`, ghi log | Người trả gõ bừa, hoặc mã của môi trường khác |
| 4 | Người gửi **không phải** `payeeMemberId` | `409`, **ghi log cảnh báo** | Đây là dấu hiệu gian lận duy nhất đáng theo dõi |
| 5 | Intent đã quá `expires_at` **hoặc đã bị thu hồi** (`revoked_at`) nhưng tiền vẫn về | **Vẫn chấp nhận**, ghi chú vào ledger là mã cũ | Tra bằng `ref_code` (UNIQUE toàn cục, không lọc theo hiệu lực) vẫn ra đúng settlement. Từ chối tiền thật là sai nặng hơn nhận muộn — xem Mục 2.3 |
| 6 | Chuyển **thiếu** tiền | Ghi đúng số thực nhận, phần còn lại vẫn nằm trong số dư | Mục 7.5 spec hệ thống |
| 7 | Chuyển **thừa** tiền | Ghi đúng số thực nhận, số dư đảo chiều | Mục 7.5 spec hệ thống |
| 8 | Ngân hàng bắn lại cùng một thông báo | Cùng fingerprint → `200`, bỏ qua | Lớp phòng vệ 3 |
| 9 | Máy người **trả** thấy mã trong thông báo **trừ tiền** | `credit_amount_pattern` không khớp, `debit_amount_pattern` khớp → tạo `AWAITING_CONFIRMATION` | QĐ-B′, Mục 9.2 |
| 10 | Sự kiện và nút "Xác nhận đã nhận" chạy cùng lúc | `FOR UPDATE` khoá dòng, một cái thắng, cái kia thấy trạng thái cuối | Mục 4.5 |
| 11 | Mất mạng lúc gửi | Hàng đợi trong Kotlin, thử lại tối đa 10 lần | Mục 3.5, 10.1 |
| 12 | Chủ nợ đã vuốt tắt ứng dụng | **Vẫn ghi nhận ngay** — Android khởi động lại tiến trình để bind listener, Kotlin tự gửi không cần Dart | QĐ-F′, Mục 3.3 |
| 12b | ROM hãng chặn rebind listener sau khi dọn nền | Bắt lại bằng lưới quét `onListenerConnected` khi ROM thả ra, miễn là thông báo còn trong thanh thông báo | Mục 3.3 |
| 12c | Máy vừa khởi động lại, chưa mở khoá lần nào | Chưa đọc được secret để ký. Bắt lại bằng cùng lưới quét sau khi mở khoá | Mục 3.3 |
| 13 | **Settlement đã ở trạng thái cuối mà tiền vẫn về** | Xem 6.2 | |
| 14 | **Chủ nợ không bật thông báo ngân hàng** | Trục A tạo `AWAITING_CONFIRMATION`, B bấm xác nhận. Không ai nghe thì về đường thủ công | Mục 9.1 |
| 14b | **Người trả chuyển khoản bằng máy khác** (điện thoại thứ hai, máy tính, Internet Banking) nên máy chạy listener không có ứng dụng ngân hàng | Trục A chết **thường trực**. Rơi đúng vào hàng `❌/✅` hoặc `❌/❌` của ma trận, **không cần nhánh mới**. Quyền vẫn báo "đã bật" nên phải phát hiện bằng *"đã từng thấy thông báo ngân hàng nào chưa"* để đổi câu chữ màn QR | Mục 9.1, 9.5 |
| 15 | Thử lại 10 lần vẫn hỏng | Dừng tự động, nhắc người dùng xác nhận thủ công | Mục 10.1 |
| 16 | **Ngân hàng đổi định dạng thông báo** | `422`, giữ `rawText`, báo admin, sửa quy tắc rồi xử lý lại | Mục 10.2 |
| 17 | Người dùng bấm xác nhận thủ công khi listener đã ghi nhận xong | Máy trạng thái từ chối: settlement đã `COMPLETED` | Mục 9.3 |
| 18 | **Người dùng vuốt xoá thông báo ngân hàng** trước khi listener kịp xử lý | Lưới quét `onListenerConnected` **không bắt lại được** — thông báo không còn trong thanh thông báo. Rơi về đường xác nhận thủ công | QĐ-M, Mục 3.3 |
| 19 | Máy A gửi được, máy B chưa báo về sau 2 phút | Màn hình A đổi câu chữ từ *"đang xử lý"* sang *"đang chờ B xác nhận"* (chưa có nút nhắc — Mục 11 dòng 7) | Mục 9.1b |

### 6.2 Ca 13 — sự kiện ngân hàng về khi settlement đã kết thúc

Ca duy nhất chưa có quy tắc trong spec gốc, và là ca tốn nhiều công phân tích nhất.

**Định nghĩa.** Một sự kiện mang `ref_code` hợp lệ vượt qua **cả ba lớp phòng vệ** — chữ ký đúng, timestamp mới, fingerprint chưa từng thấy — nhưng settlement mà mã đó trỏ tới **đã ở trạng thái cuối** (`COMPLETED`, `REJECTED` hoặc `CANCELLED`).

Nó vượt được lớp chống trùng vì fingerprint là `SHA256(pkg | rawText | postedAt)`, mà `postedAt` khác thì fingerprint khác.

#### Năm nguyên nhân thật

| # | Chuyện gì xảy ra | Hướng tiền của sự kiện | Tiền có về lần hai không |
|---|---|---|---|
| 1 | A quét QR chuyển 100k. App ngân hàng treo, A tưởng lỗi, **quét lại chuyển thêm 100k** | vào | ✅ **Có** — B nhận 200k thật |
| 2 | Máy B khởi động lại, ROM **bắn lại** thông báo cũ với `postedAt` mới | vào | ❌ Không |
| 3 | B tạo yêu cầu rồi **huỷ**. A không biết, vẫn quét mã QR cũ và chuyển | vào | ✅ **Có** — settlement đã `CANCELLED` |
| 4 | B nhìn thấy tiền trong app ngân hàng, **bấm "Xác nhận đã nhận" bằng tay** trước khi listener kịp báo | vào | ❌ Không |
| 5 | **Cả A và B đều bật thông báo**, nhưng sự kiện tiền vào của B tới **trước** sự kiện tiền ra của A — xảy ra khi máy A mất mạng một lúc rồi mới gửi được | **ra** | ❌ Không |

#### Ca 5 là hệ quả của QĐ-B′, và nó phải im lặng

Khi nghe cả hai vế, **mỗi lần chuyển khoản thành công sẽ sinh ra hai sự kiện** — một tiền ra trên máy A, một tiền vào trên máy B.

Thứ tự **bình thường** là A trước, B sau: ngân hàng trừ tiền và báo ngay, còn tiền về tài khoản B thì chậm hơn. Đi đúng thứ tự đó thì settlement chạy `PENDING` → `AWAITING_CONFIRMATION` → `COMPLETED`, không có gì bất thường (Mục 9.1).

Ca 5 là khi thứ tự **đảo lại** — máy A mất mạng một lúc, xếp hàng, rồi mới gửi được sau khi máy B đã hoàn tất. Lúc đó sự kiện của A rơi vào nhánh "settlement đã kết thúc".

Đây là đường chạy **bình thường, đúng, và xảy ra mọi lần**. Nếu nó cũng bật cảnh báo thì mỗi giao dịch thành công đều kèm một cảnh báo giả — và cảnh báo nào kêu mọi lần thì chẳng ai đọc nữa.

**Quy tắc tách:** phân biệt bằng **hướng tiền của sự kiện**, thứ server đã biết từ việc pattern nào khớp.

| Hướng của sự kiện đến muộn | Xử lý |
|---|---|
| **Tiền ra** (ca 5) | Ghi `webhook_events` với lý do `PAIRED_DEBIT_EVENT`, `processed_at = now()`. **Im lặng hoàn toàn**, không cảnh báo |
| **Tiền vào, bắn lại** (ca 2) — đã có sự kiện **được nhận** khác cùng gói, cùng mã, **cùng nguyên văn** | Lý do `REPOSTED_NOTIFICATION`, `processed_at = now()`, trả `DUPLICATE` cho máy. **Im lặng hoàn toàn** — cả màn chi tiết lẫn nhật ký trên máy |
| **Tiền vào, đã bấm tay trước** (ca 4) — settlement `COMPLETED` với `actual_amount` NULL, số tiền **khớp** `amount`, chưa có sự kiện muộn nào khác cho nó | Lý do `CONFIRMED_BEFORE_BANK`, `processed_at = now()`, trả `DUPLICATE`. **Im lặng hoàn toàn** |
| **Tiền vào, còn lại** (ca 1, 3, và ca 4 lệch số tiền) | Lý do `SETTLEMENT_ALREADY_FINAL`, **hiện cảnh báo** theo quy tắc dưới đây |

*Sửa ngày 2026-10-31.* Bản trước cảnh báo cả ca 2 và ca 4 — mỗi lần chủ nợ bấm tay trước listener (ca 4, rất thường xuyên) đều kèm một cảnh báo giả, đúng cái bẫy mà quy tắc tách ca 5 sinh ra để tránh. Hai ca này nhận ra được bằng dữ liệu, không cần đoán:

- **Ca 4** là bằng chứng ngân hàng **đầu tiên** về sau lần bấm tay, đúng số tiền. Sự kiện muộn thứ hai cho cùng settlement thì vẫn cảnh báo — có thể là lần chuyển thật thứ hai. Lệch số tiền cũng cảnh báo, vì đó là thông tin thật.
- **Ca 2** trùng **nguyên văn** với một sự kiện đã nhận. Giới hạn, nói thẳng: (a) dựa trên giả định thông báo thật có giờ giao dịch hoặc số dư, để hai lần chuyển thật (ca 1) không trùng nguyên văn — phải kiểm khi có mẫu thật (Phụ lục A); (b) `rawText` của dòng cũ bị dọn 48 giờ sau khi xử lý, bắn lại sau mốc đó thì rơi về cảnh báo — hỏng ồn ào, không mất gì.

#### Ca 1 — "chuyển khoản thứ hai", bằng số cụ thể

Nhóm có A và B. B trả trước bữa ăn 200.000đ cho cả hai, nên số dư là B `+100.000`, A `−100.000`.

A bấm Thanh toán trong hệ thống → `settlement #1` (`PENDING`, `amount = 100.000`) và `payment_intent` với `ref_code = BTL7K3M4X`.

```text
14:32:10  A quét QR, chuyển 100.000đ
          Tiền thật:  A ──100.000──▶ B      (B đã nhận: 100.000)
          Thông báo máy B: "+100,000VND ... BTL7K3M4X"   postedAt = 14:32:10
          Server: settlement #1 → COMPLETED, actual_amount = 100.000
          Số dư: A 0 · B 0                   ✅ đúng

14:32:48  App ngân hàng của A treo rồi trắng màn, A không thấy chữ "Thành công".
          A tưởng lỗi, quét lại đúng mã QR đó và chuyển lần nữa.
          Tiền thật:  A ──100.000──▶ B      (B đã nhận tổng: 200.000)
          Thông báo máy B: "+100,000VND ... BTL7K3M4X"   postedAt = 14:32:48
                                                          ↑ khác, nên fingerprint khác
          Server: tra BTL7K3M4X → settlement #1 → ĐÃ COMPLETED
```

Nếu không làm gì: thực tế A đã trả **200.000** cho món nợ **100.000**, B đang giữ thừa 100.000 của A, nhưng sổ ghi A trả 100.000 và số dư A `0` · B `0` — sổ nói hai người hết nợ nhau. **Sai 100.000đ.**

#### Vì sao không tự ghi nhận luôn cho xong

Vì ca 2 **trông giống hệt ca 1 trong dữ liệu**, mà tiền chỉ về một lần:

| | Ca 1 — chuyển thật hai lần | Ca 2 — thông báo bị bắn lại |
|---|---|---|
| Số lần A bấm chuyển | **2** | 1 |
| Tiền B thật sự nhận | **200.000** | 100.000 |
| Số thông báo máy B thấy | 2 | 2 |
| `ref_code` | `BTL7K3M4X` | `BTL7K3M4X` |
| Số tiền trong thông báo | `+100,000` | `+100,000` |
| `postedAt` của hai thông báo | khác nhau | khác nhau |

**Bốn hàng cuối giống hệt nhau.** Server nhận đúng cùng một thứ ở cả hai ca, không có cách nào phân biệt.

Cộng thêm ca 4, vốn xảy ra **rất thường xuyên** — mỗi lần chủ nợ nôn nóng hơn cái listener. Tự ghi nhận thì mỗi lần như vậy là một thanh toán ma.

#### ✅ Đã chốt: không đổi trạng thái, hiện cảnh báo

Quy tắc: **không bao giờ đổi trạng thái một settlement đã kết thúc.** Thay vào đó:

1. Ghi `webhook_events` với `processed_at = NULL` và lý do `SETTLEMENT_ALREADY_FINAL`.
2. Hiện trong **nhật ký listener trên máy** (Mục 3.6).
3. Màn **chi tiết settlement** hiện khung cảnh báo: *"Có N giao dịch ngân hàng mang mã của thanh toán này về sau khi nó đã kết thúc. Hệ thống không tự đổi trạng thái — hai bên kiểm tra lại…"*. Server chỉ cần một câu đếm trên `webhook_events` theo `ref_code`, cột đã có index sẵn (`GET /settlements/:id/bank-warnings` → `{ count }`).

Kết quả theo từng ca:

| Ca | Hệ thống làm gì | Đúng chưa |
|---|---|---|
| 1 | Sổ vẫn ghi 100k. B thấy cảnh báo, biết mình giữ thừa 100k, hai bên xử lý bằng luồng thủ công | ⚠️ Sổ tạm sai nhưng **con người nhìn thấy được** |
| 2 | Không làm gì, chỉ ghi log `REPOSTED_NOTIFICATION`, **không cảnh báo** | ✅ |
| 3 | Không làm gì, cảnh báo B rằng tiền đã về cho một yêu cầu đã huỷ | ✅ |
| 4 | Không làm gì, chỉ ghi log `CONFIRMED_BEFORE_BANK`, **không cảnh báo** (lệch số tiền thì cảnh báo) | ✅ |
| 5 | Không làm gì, **không cảnh báo**, ghi log `PAIRED_DEBIT_EVENT` | ✅ |

Đúng 4 trên 5 ca, và ca sai duy nhất **sai một cách nhìn thấy được**. Phương án tự tạo settlement thứ hai đúng 2 trên 5, và ba ca sai **sai âm thầm**. Đây là cùng một nguyên tắc dùng xuyên suốt tài liệu: hỏng ồn ào còn hơn hỏng im lặng.

**A lấy lại 100.000 bằng cách nào:** không xây gì mới. B chuyển trả A ngoài hệ thống rồi bấm *"Tôi đã thanh toán ngoài hệ thống"*, A xác nhận — đúng luồng Mục 9.3 đã có. Hoặc hai bên để lại, trừ vào bữa sau.

#### Đường nâng cấp, quyết sau khi có mẫu thật

Nếu mẫu thông báo thật hoá ra **có chứa mã giao dịch riêng của ngân hàng** (nhiều ngân hàng có), thêm một cột `bank_txn_pattern` vào `bank_rules` là phân biệt được ca 1 với ca 2 ngay: hai lần chuyển thật có hai mã giao dịch khác nhau, còn thông báo bắn lại thì cùng một mã. Khi đó ca 1 tự ghi nhận được an toàn.

Nhưng **chưa ai biết mẫu thật trông thế nào** (Phụ lục A). Thiết kế dựa trên một trường chưa chắc tồn tại là sai. Để lại sau khi hứng được mẫu ở G3-1b.

### 6.3 Đường lui tổng thể

Mọi nhánh hỏng đều rơi về **luồng xác nhận hai bước đã có sẵn** (Mục 9.3 spec hệ thống): người trả bấm *"Tôi đã thanh toán ngoài hệ thống"*, chủ nợ xác nhận.

**Tệ nhất thì hệ thống lùi về đúng hành vi hiện tại.** Không có trạng thái nào mới, không có bảng nào mới, không có màn hình nào mới để xây cho đường lui — nó đã tồn tại và đang chạy.

---

## Mục 7 — Kiểm thử và kịch bản demo

### 7.1 Tầng 1 — Unit, hàm thuần

| Hàm | Ca bắt buộc |
|---|---|
| `parseBankNotification` | Bắt đúng `2000` chứ không phải số dư `5230000`; thông báo trừ tiền **không** khớp; thiếu mã → thất bại; dấu phân cách `.` và `,` đều ra cùng số |
| `NotificationFilter` (Kotlin, JVM) | Tin OTP không lọt; `isOngoing` bị bỏ; ưu tiên `EXTRA_BIG_TEXT`; package ngoài whitelist bị bỏ |
| `buildVietQr` | Chuỗi chứa đúng `refCode`; đúng cấu trúc EMVCo; `refCode` nằm ở đầu trường nội dung |
| HMAC | Ký rồi xác minh lại khớp; sửa một byte thân yêu cầu thì không khớp |
| `refCode` | Không bao giờ sinh ký tự `I`, `O`, `U`, `L` |

### 7.2 Tầng 2 — Integration

| Ca | Kỳ vọng |
|---|---|
| Chữ ký sai | `401`, `webhook_events` **có** bản ghi, settlement **không đổi** |
| Yêu cầu ký với timestamp 10 phút trước | `401 STALE_TIMESTAMP` |
| **Sửa `X-Timestamp` thành giờ hiện tại, giữ nguyên chữ ký cũ** | `401 BAD_SIGNATURE` — timestamp nằm trong phần được ký |
| **Sự kiện xếp hàng 3 tiếng rồi mới gửi, ký lại với giờ mới** | Qua lớp 2, xử lý bình thường. `postedAt` cũ 3 tiếng **không** bị so với ngưỡng 5 phút |
| Gửi lại cùng thân (cùng khoá chống trùng) sau khi đã xử lý xong | `200`, chỉ một dòng `webhook_events`, số dư **không đổi** |
| **Gửi lại cùng khoá khi dòng cũ có `processed_at` NULL** | **Chạy lại pipeline**, settlement `COMPLETED`, vẫn chỉ một dòng `webhook_events` |
| Đối soát `ROLLBACK` giữa chừng | `webhook_events` vẫn còn làm bằng chứng, `processed_at` NULL, settlement **không đổi**, expenses **không bị khoá** |
| Hợp lệ | Settlement `COMPLETED`, expense `ACTIVE` → `LOCKED`, có `ledger_entries` |
| Người gửi không phải payee | `409`, settlement không đổi |
| Hai yêu cầu đồng thời cùng ref | Đúng một cái thành công |
| Lưu `bank_rules` với regex không khớp `sample_text` | `400`, không có dòng nào vào bảng |
| Lưu `bank_rules` mà `credit_amount_pattern` khớp cả `debit_sample_text` | `400` — kiểm chéo bước 6, Mục 2.1.3 |
| Thiết bị đã thu hồi | `401` |
| **Sự kiện tiền ra trên settlement `PENDING`** | → `AWAITING_CONFIRMATION`, `actual_amount` vẫn NULL |
| Sự kiện tiền ra mà người gửi không phải `payerMemberId` | `409` |
| **Sự kiện tiền ra tới sau khi đã `COMPLETED`** | `200`, không đổi gì, log `PAIRED_DEBIT_EVENT`, **không sinh cảnh báo** |
| Sự kiện tiền vào tới sau khi đã `COMPLETED` | `200`, không đổi gì, log `SETTLEMENT_ALREADY_FINAL`, **có** cảnh báo |
| Tiền ra rồi tiền vào, đúng thứ tự | `PENDING` → `AWAITING_CONFIRMATION` → `COMPLETED`, một settlement duy nhất |
| Parse lỗi rồi admin sửa quy tắc và bấm Xử lý lại | Sự kiện chuyển `processed_at`, settlement `COMPLETED` |
| Xử lý lại khi người dùng đã xác nhận thủ công | Không sinh settlement thứ hai; đúng số tiền thì `CONFIRMED_BEFORE_BANK`, không cảnh báo |
| Thông báo bắn lại (cùng nguyên văn, `postedAt` mới) sau khi đã `COMPLETED` | `200 DUPLICATE`, `REPOSTED_NOTIFICATION`, không cảnh báo |
| `rawText` của sự kiện **chưa xử lý** sau 48 giờ | **Vẫn còn** — QĐ-L |

### 7.3 Tầng 3 — Kịch bản demo trước hội đồng

Chuẩn bị: hai máy, máy B (chủ nợ) đã bật listener và mở màn chờ thanh toán.

| # | Thao tác | Hội đồng thấy gì |
|---|---|---|
| 1 | A quét VietQR trên màn hình B bằng **app ngân hàng thật**, chuyển 2.000đ | Thông báo ngân hàng hiện trên B, vài giây sau settlement tự chuyển `COMPLETED` và số dư cập nhật. **Không ai gõ gì** |
| 2 | Dùng Postman sửa một byte trong thân yêu cầu, giữ nguyên chữ ký | `401`, và **`webhook_events` vẫn ghi lại** yêu cầu giả mạo làm bằng chứng |
| 3 | Gửi lại đúng yêu cầu hợp lệ của bước 1 | `200 OK` nhưng số dư **không đổi** và không có dòng mới. Đây là ca ăn điểm cao nhất |
| 4 | Lấy một yêu cầu hợp lệ cũ, sửa `X-Timestamp` thành giờ hiện tại rồi gửi lại | `401` ngay ở lớp chữ ký — kẻ gian không làm mới được yêu cầu cũ vì không có secret để ký lại |
| 5 | A chuyển **thiếu**, chỉ 1.000đ | Hệ thống ghi đúng 1.000đ, phần còn lại vẫn trong số dư — không giả định người dùng chuyển đúng |
| 6 | Vào màn Quản trị, thêm một ngân hàng mới, bấm Thử ngay rồi Lưu | Thêm tích hợp ngân hàng **không build lại, không phát hành lại** |
| 7 | Thu hồi thiết bị trong màn Hồ sơ, gửi lại yêu cầu | `401` — quyền của máy thu hồi được độc lập với phiên đăng nhập |
| 8 | **Tắt thông báo ngân hàng trên máy B**, A chuyển tiền từ máy A đang bật listener | Màn A đổi ngay sang *"đã ghi nhận · đang xử lý"* mà A không bấm gì, sau 2 phút đổi sang *"chờ B xác nhận"*. **Trục A gánh, hệ thống không chết** |
| 9 | **Tắt listener cả hai máy**, A chuyển tiền | Màn QR của A đã cảnh báo trước *"bạn sẽ cần bấm xác nhận thủ công"*. A bấm, B xác nhận — đúng hệ thống hôm nay |
| 10 | Sửa `credit_amount_pattern` thành regex sai, chuyển tiền, rồi vào màn Quản trị sửa lại và bấm **Xử lý lại** | Sự kiện lỗi được parse lại và settlement hoàn tất — chứng minh ngân hàng đổi định dạng không làm mất giao dịch |

Bước 2, 3, 4 là ba kịch bản mà spec Mục 8.2 bắt buộc phải demo. Chúng **vẫn còn nguyên** sau khi bỏ mock gateway.

Bước 8, 9, 10 là phần đáng trình bày nhất về mặt kỹ thuật: hệ thống **không có điểm hỏng duy nhất**. Tắt thông báo thì tụt tầng, mất mạng thì xếp hàng, ngân hàng đổi định dạng thì sửa cấu hình rồi chạy lại — không ca nào làm mất một giao dịch.

---

## Mục 8 — Thay đổi cần áp vào spec hệ thống và kế hoạch

### 8.1 Spec hệ thống `2026-09-01-quan-ly-chi-tieu-nhom-design.md`

| Mục | Thay đổi |
|---|---|
| **2 Phạm vi** | *"Kết nối tài khoản ngân hàng thật"* chuyển từ **ngoài phạm vi** sang **trong phạm vi**, kèm giới hạn: chỉ **đọc thông báo**, không gọi API ngân hàng, không giữ tiền, không chuyển tiền |
| **7.5** | Thay *"đường tự động qua Mock Payment Gateway"* bằng cổng lắng nghe. Gỡ mâu thuẫn số tiền thực nhận theo kết luận 4.6 |
| **8.2** | Thay toàn bộ đặc tả Mock Payment Gateway bằng Mục 1 và Mục 4 tài liệu này |
| **9.2** | Thay sequence diagram bằng diagram ở Mục 1. Đổi tên endpoint |
| **7.5** *(bổ sung)* | Ghi ma trận hai trục ở Mục 9.1 thành một phần chính thức của đặc tả ghi nhận thanh toán. Nói rõ `AWAITING_CONFIRMATION` có thể là **trạng thái quá cảnh** chứ không chỉ là điểm dừng chờ người |
| **10 Quy tắc** | QT-11, QT-12, QT-13 giữ nguyên tinh thần, sửa lại cho đúng nguồn phát mới. Thêm ba quy tắc mới: *người báo nhận tiền phải là `payeeMemberId`*; *người báo đã gửi tiền phải là `payerMemberId`*; *sự kiện tiền ra không bao giờ được chuyển settlement sang `COMPLETED`* |
| **13 Kiểm thử** | Bổ sung các ca ở Mục 7 |
| **14 Rủi ro** | Thêm: phụ thuộc máy Android thật và tài khoản ngân hàng thật lúc demo; định dạng thông báo không được ngân hàng công bố nên có thể đổi bất cứ lúc nào |
| **15 Hướng phát triển** | Thêm gạch đầu dòng sinh regex bằng LLM (Mục 2.5); thêm hỗ trợ iOS khi nào Apple mở API |

### 8.2 Kế hoạch Đợt 3

**Bỏ hẳn G3-1** (Mock Payment Gateway, 6 ngày công). Không tạo `mock-gateway/`.

**G3-2 đổi nội dung**, giữ nguyên vai trò "ba lớp phòng vệ".

Gói mới thay vào:

| Mã | Nội dung | Làn | Ước lượng |
|---|---|---|---|
| G3-1a | VietQR thật, `payment_intents`, `refCode` | Backend | 3 ngày |
| G3-1b | `bank_rules` (kèm `channel`, cặp pattern vào/ra), sáu bước kiểm, màn quản trị, danh sách lỗi và nút Xử lý lại | Backend + Mobile | 4 ngày |
| G3-1c | `listener_devices`, đăng ký và thu hồi | Backend + Mobile | 2 ngày |
| G3-2′ | Endpoint, ba lớp phòng vệ, parser hai hướng, đối soát | Backend | 7 ngày |
| G3-8′ | Listener Kotlin, bộ lọc, cầu nối, hàng đợi kèm trần thử lại, màn công bố, chọn kênh | **Mobile** | 7 ngày |

Tổng **23 ngày công**, so với 12 ngày của G3-1 cộng G3-2 cũ. Chênh 11 ngày là giá của việc làm thật thay vì giả lập, cộng thêm ba tầng suy giảm ở Mục 9 và hai đường leo thang lỗi ở Mục 10.

> Ba ngày tăng thêm so với bản trước của tài liệu này nằm ở Mục 9 và Mục 10, và chúng mua về thứ đắt nhất: hệ thống **vẫn chạy** khi người dùng không bật thông báo, khi mạng hỏng, và khi ngân hàng đổi định dạng. Không có chúng thì cả kiến trúc treo trên một giả định chưa ai kiểm.

**Thứ tự bắt buộc:** G3-1b phải xong **trước** G3-8′, và việc đầu tiên của G3-1b là *hứng mẫu thông báo thật* — cả mẫu **tiền vào lẫn tiền ra**. Không có mẫu thì không viết được regex, và không có regex thì không có gì để test.

### 8.3 Phân công

**✅ Đã chốt: chấp nhận 20 ngày công, giữ đủ 5 gói.**

Đợt 3 có ràng buộc bắt buộc: *"Hai nhánh này **không được giao cho cùng một người**."* Nhánh mobile cũ là G3-7 hoạt động ngoại tuyến, nhánh backend cũ là G3-1 cộng G3-2.

Thiết kế mới **thêm một nhánh mobile thứ hai** (G3-8′) cạnh nhánh ngoại tuyến đã có. Hai ràng buộc gán người:

1. **G3-8′ phải giao cho người cầm máy Android thật có tài khoản MB Bank hoặc VPBank.** Không ai khác hứng được mẫu thông báo và không ai khác test được. Đây là ràng buộc cứng, không thương lượng được bằng cách chia lại việc.
2. G3-8′ và G3-7 (ngoại tuyến) là hai làn mobile chạy song song, **không giao cho cùng một người**, cùng lý do mà kế hoạch gốc đã nêu cho hai nhánh kia.

---

---

## Mục 9 — Suy giảm có kiểm soát khi thiếu thông báo

### 9.0 Giả định đã bị bỏ sót, và một mô hình sai

**Giả định bị bỏ sót.** Mục 1 đến Mục 8 ngầm cho rằng **chủ nợ đã bật thông báo biến động số
dư**. Giả định đó chưa bao giờ được kiểm, và nó sai thường xuyên: nhiều người tắt thông báo
ngân hàng, nhiều ngân hàng thu phí SMS nên người dùng huỷ dịch vụ, và Vietcombank còn **không
gửi thông báo cho giao dịch dưới 50.000đ** (Phụ lục A).

**Mô hình sai.** Bản đầu của mục này mô tả "thang suy giảm ba tầng", như thể máy A chỉ vào
cuộc khi máy B thất bại. Sai. Hai máy nghe **hai sự kiện khác nhau, vào hai thời điểm khác
nhau, phục vụ hai mục đích khác nhau** — chúng là hai trục độc lập, không phải ba bậc thang.

| Máy | Nghe sự kiện | Xảy ra khi nào | Để làm gì |
|---|---|---|---|
| **A** người trả | Tiền **ra** | **Gần như tức thì** — ngân hàng trừ tiền và báo ngay | Cho A biết hệ thống đã ghi nhận. Tạo bản ghi nếu B không nghe |
| **B** người nhận | Tiền **vào** | **Chậm hơn** — vài giây tới vài phút, tuỳ liên ngân hàng | Hoàn tất settlement, cập nhật số dư |

Khoảng trễ giữa hai sự kiện là lý do trục A tồn tại **kể cả khi trục B hoạt động tốt**: trong
mấy giây đó A đang nhìn màn hình QR và không biết chuyện gì đang xảy ra.

### 9.1 Ma trận hai trục

| Máy A nghe | Máy B nghe | Diễn biến | Ai phải bấm |
|:---:|:---:|---|---|
| ✅ | ✅ | `PENDING` → `AWAITING_CONFIRMATION` *(tức thì)* → `COMPLETED` *(vài giây sau)* | **Không ai** |
| ✅ | ❌ | `PENDING` → `AWAITING_CONFIRMATION` *(tức thì)* | B xác nhận |
| ❌ | ✅ | `PENDING` → `COMPLETED` *(khi tiền về máy B)* | **Không ai** |
| ❌ | ❌ | A bấm "Tôi đã thanh toán" → `AWAITING_CONFIRMATION` | A bấm, B xác nhận |

Bốn ô dùng **chung một máy trạng thái** đã có ở Mục 7.5 spec hệ thống. Không trạng thái mới,
không bảng mới, không màn hình mới. Ô cuối **chính là hệ thống hôm nay**.

Chú ý ô thứ nhất: `AWAITING_CONFIRMATION` ở đó là **trạng thái quá cảnh**, không phải điểm
dừng. Nó tồn tại vài giây rồi tự chuyển tiếp. Đây là điểm mà bản đầu bỏ sót hoàn toàn.

#### Trục là **thiết bị**, không phải con người

Hai cột trên đọc là *"máy A"* và *"máy B"* cho gọn, nhưng câu hỏi thật là:

> **Cái máy đang chạy listener có nhận được thông báo của ngân hàng đó không?**

Không phải *"người này có dùng ứng dụng không"*, cũng không phải *"người này có bật quyền
không"*. Phân biệt này quan trọng vì nó gom mọi nguyên nhân về cùng một chỗ:

| Nguyên nhân một trục không nghe được | Tính chất |
|---|---|
| Chưa cấp quyền đọc thông báo, hoặc chưa bật kênh nào | Thường trực, **máy tự biết** (Mục 9.5) |
| **Ứng dụng ngân hàng nằm trên máy khác** — người dùng chuyển khoản bằng điện thoại thứ hai, máy tính, hoặc Internet Banking trên trình duyệt | Thường trực, nhưng **máy không tự biết** — xem bên dưới |
| Người dùng vuốt xoá thông báo trước khi listener kịp đọc | Nhất thời, ngẫu nhiên |
| ROM hãng dọn nền, thu hồi bind của listener | Nhất thời |
| Máy vừa khởi động lại, chưa mở khoá lần nào | Nhất thời |
| Mất mạng lúc gửi | Nhất thời, có hàng đợi bù (Mục 3.5) |

Ca **ứng dụng ngân hàng nằm trên máy khác** không sinh ra ô thứ năm nào trong ma trận: nó rơi
đúng vào hàng `❌/✅` hoặc `❌/❌` tuỳ máy bên kia. Máy trạng thái, bảng dữ liệu, màn hình —
không thứ nào phải đổi. Đây là lý do ma trận được dựng theo *"có nghe được không"* ngay từ đầu
thay vì theo từng nguyên nhân cụ thể: thêm một nguyên nhân mới chỉ là thêm một dòng vào bảng
trên, không phải thêm một nhánh vào hệ thống.

Nhưng nó **khác mọi nguyên nhân còn lại ở một điểm**, và điểm đó có hậu quả thật: xem Mục 9.5.

#### Cây quyết định

```mermaid
flowchart TD
    S["A chuyển khoản thành công<br/>nội dung mang mã BTL7K3M4X"] --> A1{"Máy A có nghe được<br/>thông báo tiền RA?"}

    A1 -->|"Có — gần như tức thì"| P1["settlement → AWAITING_CONFIRMATION<br/>Màn hình A: 'Đã ghi nhận · đang xử lý'"]
    A1 -->|"Không"| P0["settlement vẫn PENDING<br/>Màn hình A: 'Đang chờ tiền về'"]

    P1 --> B1{"Máy B có nghe được<br/>thông báo tiền VÀO?"}
    P0 --> B1

    B1 -->|"Có — vài giây tới vài phút"| OK["settlement → COMPLETED<br/>số dư cập nhật<br/>Màn hình A tự đổi sang 'Hoàn tất'"]
    B1 -->|"Không"| W{"settlement đang ở<br/>trạng thái nào?"}

    W -->|"AWAITING_CONFIRMATION"| C1["B thấy banner, bấm xác nhận"]
    W -->|"PENDING"| C2["A bấm 'Tôi đã thanh toán'<br/>rồi B bấm xác nhận"]

    C1 --> OK
    C2 --> OK
```

Cả hai nhánh câu hỏi đều là **"có nghe được thông báo hay không"**, không phải *"ứng dụng có
đang chạy hay không"*. Sau QĐ-F′, trạng thái ứng dụng không còn nằm trong cây này.

### 9.1b Phản hồi tức thì cho người trả

Đây là yêu cầu riêng, và nó là lý do chính khiến trục A phải luôn chạy chứ không chỉ làm
đường lui.

**Vấn đề:** A vừa bấm chuyển trong app ngân hàng, quay lại app nhóm, và nhìn thấy… vẫn cái mã
QR như cũ. Tiền đã rời tài khoản A rồi, nhưng hệ thống chưa biết, vì nó đang đợi **máy B**.
Khoảng trễ đó có thể vài giây, có thể vài phút nếu liên ngân hàng chậm, có thể lâu hơn nếu máy
B đang mất mạng. Trong lúc đó A không biết mình nên chờ hay nên bấm lại.

**Cách giải:** sự kiện tiền ra trên máy A đẩy settlement sang `AWAITING_CONFIRMATION` **ngay**,
và màn hình đổi theo.

```text
Trước khi A chuyển
    │  Màn QR: "Quét mã để chuyển 100.000đ"
    │
A bấm chuyển trong app ngân hàng — ngân hàng trừ tiền và báo ngay
    │
    ▼  (dưới một giây)
    │  settlement: PENDING → AWAITING_CONFIRMATION
    │  Màn A:  "✓ Đã ghi nhận chuyển khoản · đang xử lý"
    │
    ▼  (vài giây tới vài phút — tiền về tài khoản B)
    │  settlement: AWAITING_CONFIRMATION → COMPLETED
    │  Màn A:  "🎉 Hoàn tất"   ·   số dư cập nhật
```

#### "Đang xử lý" và "chờ xác nhận" là cùng một trạng thái, khác cách hiển thị

Cám dỗ ở đây là thêm một trạng thái thứ sáu kiểu `PROCESSING`. **Không làm.** Spec Mục 7.5 có
đúng năm trạng thái, và thêm một cái nghĩa là sửa enum, sửa `SettlementBalanceViewEntity`, sửa
máy trạng thái, sửa mọi chỗ giao diện rẽ nhánh theo trạng thái — để diễn đạt một thứ **thuần
tuý thuộc về cách trình bày**.

Dùng lại `AWAITING_CONFIRMATION`, và để **thời gian trôi** quyết định câu chữ:

| Đã ở `AWAITING_CONFIRMATION` bao lâu | Màn hình A hiện | Vì sao |
|---|---|---|
| Dưới 2 phút | *"Đã ghi nhận chuyển khoản · đang xử lý"* | Nhiều khả năng máy B sắp báo về, A chỉ cần chờ |
| Quá 2 phút | *"Đang chờ B xác nhận"* | Tự động có vẻ không tới. Chuyển sang kỳ vọng cần người |

Mốc "bao lâu" tính từ lúc màn QR **thấy** trạng thái này lần đầu — server không trả thời điểm
chuyển trạng thái, và màn QR chỉ mở được từ `PENDING` nên mốc này đủ sát. Bản đầu định thêm nút
nhắc B sau 2 phút; chưa làm vì chưa có kênh đẩy để nhắc (Mục 11 dòng 7, 8).

Khi trạng thái rời `PENDING`, màn QR **thay chỗ mã QR** bằng khung trạng thái, để người trả không
quét lại một mã đã trả.

Không cần hỏi server xem B có bật listener hay không. Thời gian trôi đã là tín hiệu đủ tốt, và
nó **luôn đúng** — kể cả khi B có listener mà máy B đang mất mạng.

#### Màn hình A cập nhật bằng cách nào

Hệ thống **chưa có thông báo đẩy** (spec Mục 7.7 — FCM chưa triển khai). Nên trong lúc màn QR
còn mở, ứng dụng **hỏi lại server mỗi 3 giây**:

```http
GET /settlements/:id   → đã có sẵn trong module settlements, không thêm endpoint mới
```

Chỉ hỏi khi màn hình đang mở, và dừng ngay khi thấy trạng thái cuối. A đóng màn hình đi thì
lần mở sau thấy kết quả — không mất gì.

```text
ponytail: hỏi lại mỗi 3 giây thay vì dựng WebSocket hay FCM. Màn hình này
sống vài chục giây, và chỉ một người mở. Nếu sau này cần phản hồi tức thì ở
nhiều màn khác thì mới tính tới kênh đẩy.
```

### 9.2 Trục A — đọc thông báo tiền ra trên máy người trả

#### Vì sao nó không phá QĐ-B

QĐ-B gốc loại máy người trả vì *"chỉ chứng minh được đã gửi, không chứng minh đã đến đúng người"*. Lý lẽ đó **vẫn đúng nguyên vẹn** — và chính vì thế sự kiện tiền ra **không được phép** `COMPLETED`.

Nhưng nó thừa đủ cho một hành động yếu hơn. So sánh với luồng thủ công đang chạy:

| | A bấm "Tôi đã thanh toán ngoài hệ thống" | Listener đọc thông báo tiền ra của A |
|---|---|---|
| Bằng chứng | Lời khai của A | **Thông báo ngân hàng trên máy A** |
| Kết quả | `AWAITING_CONFIRMATION` | `AWAITING_CONFIRMATION` |
| B phải xác nhận | Có | Có |

Cột phải **mạnh hơn** cột trái về bằng chứng, và cho ra **cùng một trạng thái**. Không có rủi ro mới nào được thêm vào hệ thống — chỉ bỏ đi một lần bấm nút.

#### Zero dòng Kotlin

Bộ lọc ở Mục 3.2 **chưa bao giờ kiểm hướng tiền** — nó chỉ lọc package và mã tham chiếu. Thông báo trừ tiền của A **đã và đang được gửi lên server**; hiện server trả `422`.

Thay đổi duy nhất nằm ở `bank-notification.service.ts`: khi `credit_amount_pattern` không khớp, thử tiếp `debit_amount_pattern` trước khi bỏ cuộc.

#### Quy tắc xử lý sự kiện tiền ra

```text
1. Người gửi yêu cầu phải là settlement.payerMemberId   (gương của check payee)
       không khớp → 409, log cảnh báo

2. Theo trạng thái hiện tại của settlement:
       PENDING                → AWAITING_CONFIRMATION, ghi ledger
       AWAITING_CONFIRMATION  → không đổi, 200 (đã ở đúng chỗ rồi)
       COMPLETED              → không đổi, log PAIRED_DEBIT_EVENT, im lặng (Mục 6.2 ca 5)
       REJECTED / CANCELLED   → không đổi, log, cảnh báo A rằng tiền đã rời tài khoản
                                cho một yêu cầu đã kết thúc
```

**Trục A không bao giờ ghi `actual_amount`.** Số tiền trong thông báo tiền ra là số A *gửi
đi*, không phải số B *nhận được* — phí liên ngân hàng, chuyển nhầm, sai số đều nằm ở khoảng
giữa. `actual_amount` chỉ được ghi bởi sự kiện tiền **vào** hoặc bởi thao tác xác nhận của B.

Đây cũng là lý do trục A không được phép `COMPLETED`: nó biết **tiền đã đi**, không biết **bao
nhiêu đã đến**.

#### Giao diện hai phía

- **Phía A:** màn QR đổi ngay sang *"✓ Đã ghi nhận chuyển khoản · đang xử lý"*, rồi tự đổi
  tiếp sang *"Hoàn tất"* khi trục B báo về. Câu chữ theo thời gian trôi, xem Mục 9.1b.
- **Phía B:** banner chờ xác nhận ở đầu chi tiết nhóm và trong tab Số dư — **đã tồn tại** theo
  Mục 7.5 spec hệ thống. Nếu trục B hoạt động thì banner này thường **không kịp xuất hiện**,
  vì settlement đã `COMPLETED` trước khi B mở ứng dụng.

### 9.3 Đường thủ công và nút xác nhận

**Nút xác nhận thủ công luôn hiện, ở mọi tầng, không bao giờ ẩn.** Listener là thứ tăng tốc, không phải điều kiện để hệ thống chạy. Ẩn nút đi là biến một tính năng tiện lợi thành một điểm hỏng duy nhất.

Nút nằm **ngay trên màn hình QR** để A không phải đi tìm.

#### Chống bấm trùng là miễn phí

Lo ngại *"listener đã ghi nhận rồi mà người dùng vẫn bấm thủ công"* **không cần cơ chế mới**. Máy trạng thái ở Mục 7.5 spec hệ thống đã xử lý:

| Trạng thái lúc bấm | Kết quả |
|---|---|
| `PENDING` | Chuyển `AWAITING_CONFIRMATION` — đúng ý người bấm |
| `AWAITING_CONFIRMATION` | Đã ở đó rồi, nút hiện dạng chờ, không bấm được |
| `COMPLETED` | Nút biến mất, hiện *"Đã hoàn tất lúc 14:32"* |

Và ca chạy đua — listener ghi nhận đúng lúc người dùng bấm — đã được `FOR UPDATE` ở Mục 4.5 lo. Một cái thắng, cái kia thấy trạng thái mới.

### 9.4 Ba kênh nghe, và cái giá trung thực của chúng

QĐ-J cho người dùng chọn kênh. Về mặt mã nguồn **không tốn gì** — `bank_rules.package_name` vốn nhận bất kỳ package nào:

| Kênh | `package_name` | Đánh giá |
|---|---|---|
| `PUSH` | `com.mbmobile` | ✅ Đáng tin nhất, là đường chính |
| `SMS` | app tin nhắn mặc định | ✅ Đọc **thông báo** app tin nhắn hiện ra — **không cần quyền `READ_SMS`** |
| `EMAIL` | `com.google.android.gm` | ⚠️ Cùng cơ chế nhưng Gmail chỉ hiện tiêu đề và đoạn trích bị cắt. Mã tham chiếu **thường không nằm trong đoạn trích** |

**Kênh `EMAIL` được khai báo nhưng không được hứa.** Để ngỏ trong bảng vì nó miễn phí; màn cài đặt ghi rõ *"ít tin cậy, chỉ dùng khi không có kênh khác"*. Không xây gì riêng cho nó.

#### Hệ quả riêng tư phải nói thẳng

Bật kênh `SMS` nghĩa là listener **nhìn qua mọi thông báo tin nhắn**, không chỉ tin ngân hàng. Bộ lọc mã tham chiếu vẫn chặn tất cả, nên vẫn **không có gì rời khỏi máy** — nhưng diện tích quét rộng hơn hẳn, và màn công bố ở Mục 3.4 **phải nói đúng điều đó**:

> *"Bật kênh Tin nhắn: ứng dụng sẽ xem qua thông báo tin nhắn trên máy bạn. Chỉ tin nhắn chứa mã giao dịch của nhóm mới được giữ lại và gửi đi; mọi tin khác bị bỏ ngay tại chỗ."*

Vì vậy kênh là **opt-in riêng từng cái**, mặc định chỉ bật `PUSH`. Server trả toàn bộ danh mục kèm `channel`; ứng dụng chỉ ghi package của kênh được tick vào whitelist của Kotlin.

### 9.5 Ngăn ca này xảy ra ngay từ đầu

Rẻ hơn mọi đường lui. Ba chỗ nhắc, không chỗ nào chặn đường người dùng:

| Chỗ | Nội dung | Khi nào hiện |
|---|---|---|
| Màn **Số dư** của chủ nợ | *"Bật thông báo ngân hàng để tự động ghi nhận khi có người trả bạn"* | Khi có người đang nợ mình mà chưa bật kênh nào |
| Màn **QR** của người trả | *"Chưa bật thông báo — bạn sẽ cần bấm xác nhận thủ công sau khi chuyển"* | Luôn hiện khi chưa bật kênh nào |
| Màn **QR** của người trả | *"Máy này chưa từng nhận thông báo ngân hàng nào — nếu bạn chuyển bằng máy khác, hãy bấm Tôi đã chuyển khoản"* | Đã bật kênh nhưng **chưa từng** thấy thông báo ngân hàng nào trên máy này |
| Màn **Hồ sơ** | Trạng thái từng kênh, nút bật nhanh | Luôn |

Dòng ở màn QR là dòng quan trọng nhất: nó **nói trước hậu quả** thay vì để người dùng phát hiện sau khi đã chuyển tiền xong.

**Một ranh giới phải giữ: nhắc, không chặn.** Có app chặn hẳn lối vào khi một quyền chưa được
cấp — hợp lý với app mà quyền đó *là* sản phẩm (app đọc SMS để lọc rác, app quản lý thông báo).
Không hợp lý ở đây: nghe thông báo ngân hàng là một tính năng **phụ, tuỳ chọn**, và toàn bộ
Mục 9 tồn tại để chứng minh điều ngược lại — không bật cũng không hỏng gì. Chặn cửa vào app vì
một tính năng phụ là tự mâu thuẫn với chính thiết kế này, và đẩy người dùng gỡ app trước khi
họ kịp thấy giá trị gì.

#### Nhắc theo trạng thái thật, không theo cờ app tự nhớ

Cả ba chỗ trên đều hỏi **đúng một câu**: *"máy này có đang bật nghe không"* — và đó là câu máy
**luôn tự biết chắc được**, không cần đoán. Android cho sẵn:

```kotlin
// ListenerBridge.isPermissionGranted — đọc thẳng danh sách listener đang bật, cùng nguồn mà
// NotificationManagerCompat.getEnabledListenerPackages đọc; không phải kéo androidx.core vào app.
Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
    .split(':').any { ComponentName.unflattenFromString(it) == ComponentName(context, BankNotificationListener::class.java) }
```

Đây chính là hàm bước F dùng để xác nhận lúc bật lần đầu (Mục 3.4). Dùng lại nó — qua
`ListenerBridge` (Mục 3.0) — để **mọi lần** ba màn trên render đều hỏi trạng thái thật, thay vì
tin vào một cờ `isEnabled` app tự lưu từ lúc bật.

**Vì sao cờ tự nhớ không đủ.** Quyền này có thể mất đi mà app không hề được báo:

- Cập nhật app xong quên gọi lại `requestRebind` (chính cái bẫy ở Mục 3.4)
- ROM hãng tự thu hồi quyền sau một đợt dọn nền
- Người dùng vào thẳng cài đặt hệ thống tắt tay, không qua app

Cờ lưu từ lúc bật vẫn báo "đã bật" trong cả ba trường hợp, nên banner im lặng — đúng kiểu hỏng
**âm thầm** mà toàn tài liệu này tránh. Hỏi trạng thái thật mỗi lần render thì ba trường hợp
trên lộ ra ngay ở lần mở màn kế tiếp, không cần người dùng tự phát hiện sau khi lỡ một giao dịch.

#### Lỗ hổng phát hiện: quyền đã bật nhưng ứng dụng ngân hàng ở máy khác

`getEnabledListenerPackages()` trả lời câu *"máy này có đang bật nghe không"*. Với ca **người
dùng chuyển khoản bằng điện thoại thứ hai, máy tính, hoặc Internet Banking trên trình duyệt**
(Mục 9.1), câu trả lời là **có** — quyền đã cấp, listener đang chạy, kênh đã bật. Nhưng ứng
dụng ngân hàng không nằm trên máy này, nên **sẽ không bao giờ có thông báo nào để nghe**.

Hậu quả: ba chỗ nhắc ở bảng trên **im lặng**, và dòng quan trọng nhất — *"Chưa bật thông báo —
bạn sẽ cần bấm xác nhận thủ công"* ở màn QR — **không hiện**, vì điều kiện hiện của nó là
"chưa bật kênh nào". Người trả chuyển tiền xong, quay lại màn QR, và chờ một phản hồi tức thì
**không bao giờ tới**. Đây đúng là kiểu hỏng âm thầm mà cả Mục 9 này tồn tại để tránh — chỉ
khác là lần này nó lọt qua vì ta hỏi **sai câu**.

Đáng chú ý: ca này **không hiếm**. Màn QR của hệ thống hiển thị mã trên máy *người trả*, nên
để quét, người trả phải chĩa ứng dụng ngân hàng vào chính màn hình mình đang cầm — bất tiện
nếu cả hai ứng dụng cùng một máy (phải lưu ảnh rồi dùng chức năng quét-từ-thư-viện của app
ngân hàng). Dùng **hai máy** lại là cách quét **tự nhiên và tiện hơn**. Nói cách khác, cấu
hình làm chết trục A chính là cấu hình dễ chịu nhất để thao tác.

**Cách phát hiện — và vì sao cách hiển nhiên lại không dùng được.** Phản xạ đầu tiên là hỏi
`PackageManager` xem có ứng dụng ngân hàng nào trong danh sách `bank_rules` đang được cài hay
không. Vướng hai chỗ:

- Từ Android 11 (API 30), gói khác bị **lọc khỏi tầm nhìn** trừ khi khai báo sẵn trong
  `<queries>` của manifest. Mà danh sách gói lại đến từ `bank_rules` — **động, do máy chủ
  cấp** — nên không thể khai báo tĩnh được. Khai báo cứng danh sách ngân hàng hiện có thì ngân
  hàng thêm sau qua `bank_rules` lại vô hình, phá đúng lời hứa *"thêm ngân hàng không cần phát
  hành lại ứng dụng"* (QĐ-B, Mục 2.1).
- Quyền `QUERY_ALL_PACKAGES` gỡ được giới hạn đó nhưng bị Google Play hạn chế cho vài nhóm ứng
  dụng chuyên biệt; ứng dụng chia tiền nhóm **không thuộc nhóm nào trong số đó**.

**Cách dùng được, rẻ hơn hẳn:** listener vốn đã nhìn thấy mọi thông báo, nên để nó ghi lại
**mốc thời gian lần gần nhất thấy thông báo từ một gói nằm trong whitelist** — một giá trị
`Long` trong `SharedPreferences`, không quyền mới, không khai báo manifest, và **tự động đúng
với cả ngân hàng thêm sau qua `bank_rules`**. Chưa từng thấy lần nào thì màn QR đổi câu chữ:

> *"Máy này chưa từng nhận thông báo ngân hàng nào. Nếu bạn chuyển khoản bằng máy khác hoặc
> trên máy tính, hãy bấm **Tôi đã chuyển khoản** sau khi chuyển xong."*

Câu này **đúng cả khi suy đoán sai**: máy mới cài thật sự chưa thấy thông báo nào, và lời
khuyên "bấm xác nhận thủ công" không hại gì nếu hoá ra trục A vẫn chạy. Nó tự sửa sau giao
dịch đầu tiên nghe được.

```text
ponytail: một mốc thời gian trong SharedPreferences, không bảng, không đồng bộ
lên máy chủ, không PackageManager. Chỉ nâng lên nếu cần phân biệt theo từng
ngân hàng — hiện tại "có từng thấy thông báo ngân hàng nào chưa" là đủ để đổi
câu chữ ở đúng một màn hình.
```

Phải nói rõ giới hạn: đây là **suy đoán hành vi, không phải sự thật**. Máy có app ngân hàng
nhưng người dùng tắt thông báo ở tầng hệ thống cũng cho cùng kết quả. Vì vậy nó chỉ được dùng
để **đổi câu chữ cảnh báo**, tuyệt đối không dùng để chặn tạo mã QR hay đổi hành vi nghiệp
vụ — đúng ranh giới *nhắc, không chặn* ở trên.

```text
ponytail: hỏi trực tiếp getEnabledListenerPackages() mỗi lần ba màn này build,
không cache qua phiên. Việc này rẻ (không có I/O, không gọi mạng) và màn nào
cũng chỉ hỏi một lần mỗi lần mở, nên không cần tầng cache cho một phép gọi rẻ.
```

---

## Mục 10 — Vòng đời lỗi: thử lại, leo thang, và sửa quy tắc

Hai đường leo thang **khác nhau về người xử lý**, không được trộn.

| | Mục 10.1 — Không gọi được server | Mục 10.2 — Parse không ra |
|---|---|---|
| Hỏng ở đâu | Giữa máy và server | Trong quy tắc parse |
| Ai sửa được | **Người dùng** (xác nhận thủ công) | **Admin** (sửa regex) |
| Admin có nút nào không | **Không** | Có |

### 10.1 Sự kiện không gửi được — người dùng tự giải quyết

Máy đã đọc đúng thông báo, nhưng không gọi được server: mất mạng, server sập, lỗi `5xx`.

**Thử lại:** mỗi bản ghi trong hàng đợi Kotlin mang thêm `attempts`, tăng mỗi lần thử hỏng. Xả hàng ở đúng hai mốc đã có — có thông báo mới, hoặc Dart gọi `flush` lúc mở ứng dụng (Mục 3.5). Không thêm bộ lập lịch, không `WorkManager`.

**Mốc 10 lần** (QĐ-K, sửa 2026-10-28 — Mục 12.5). Đủ 10 lần thì đánh dấu `needsAttention` để
**nhắc**, nhưng **không ngừng thử**:

1. Nhật ký listener ghi *"Chưa gửi được sau 10 lần thử — vẫn tự thử lại"*, và màn cài đặt hiện khung đỏ kèm mã tham chiếu, nút **Gửi lại ngay** (bỏ qua thời gian chờ) và nút **Bỏ** (xoá khỏi hàng đợi).
2. Người dùng có thể đi luồng thủ công ở Mục 9.3 nếu không muốn chờ. Nếu sau đó sự kiện vẫn tới được server thì rơi vào quy tắc trạng thái cuối không đổi (Mục 6.2) — không ghi nhận hai lần.

Bản đầu định hiện thêm một dòng ở màn chi tiết settlement. Chưa làm: máy chỉ biết mã tham chiếu,
không biết mã đó thuộc settlement nào (Mục 11 dòng 4).

**Không báo admin.** Máy của một người dùng không gọi được server là việc admin không có nút nào để bấm. Nếu server sập thật thì đã có cảnh báo hạ tầng; nếu chỉ máy đó hỏng thì chỉ người đó sửa được, bằng cách bấm xác nhận.

```text
// ponytail: giãn cách theo cấp số nhân, trần 60 phút, nhưng vẫn KHÔNG có bộ lập lịch —
// giãn cách chỉ quyết định "dịp này có nên thử không". Sửa 2026-10-28 (Mục 12.5): bản cũ
// "trần cứng 10 lần, không backoff" bỏ cuộc sau 10 lần mở app khi server sập một buổi.
```

### 10.2 Parse không ra — admin sửa quy tắc rồi xử lý lại

Nguyên nhân chính: **ngân hàng đổi định dạng thông báo mà không báo ai**. Không ngân hàng nào công bố định dạng (Phụ lục A), nên cũng không ngân hàng nào thông báo khi đổi. Đây không phải rủi ro giả định — nó **sẽ** xảy ra.

#### Hệ thống biết mình hỏng, bằng cách nào

Sự kiện đã qua cả ba lớp phòng vệ, mang mã tham chiếu hợp lệ, nhưng không pattern nào khớp. Dấu hiệu rất mạnh: **mã tham chiếu là của chính hệ thống ta sinh ra**, nên thông báo này chắc chắn là một giao dịch thật của nhóm. Parse không ra nghĩa là **quy tắc sai, không phải thông báo rác**.

```text
Ghi webhook_events:
    processed_at = NULL
    failure_reason = 'PARSE_FAILED'
    raw_payload giữ nguyên rawText        ← QĐ-L, không xoá sau 48h
Trả 422
```

#### Ba người cùng biết

| Ai | Thấy gì | Ở đâu |
|---|---|---|
| **Người dùng** | *"Không đọc được thông báo này. Đã báo quản trị — bạn có thể xác nhận thủ công."* | Nhật ký listener, Mục 3.6 |
| **Admin** | Huy hiệu đỏ *"3 sự kiện chưa đọc được"* trên từng dòng ngân hàng | Màn Cấu hình ngân hàng, Mục 5 |
| **Chủ nợ** | Banner chờ xác nhận thủ công | Đường thủ công, Mục 9.3 |

Người dùng **không bị kẹt chờ admin**. Họ được chỉ sang đường thủ công ngay.

#### Admin sửa và xử lý lại

```http
GET  /admin/bank-rules/:id/failures   → danh sách sự kiện chưa parse được, kèm rawText
POST /admin/bank-rules/:id/reprocess  → chạy lại parse cho các sự kiện đó bằng quy tắc hiện tại
```

Quy trình:

1. Admin mở danh sách lỗi, **đọc rawText thật** — chính là mẫu mới mà ngân hàng vừa đổi sang.
2. Dán vào ô `sample_text`, sửa regex, bấm **Thử ngay** (Mục 5) để xem có bắt đúng số tiền không.
3. Lưu — sáu bước kiểm chạy lại.
4. Bấm **Xử lý lại**. Mỗi sự kiện đi lại đúng luồng đối soát ở Mục 4.5.

**Xử lý lại an toàn tự nhiên.** Không cần cờ, không cần khoá mới:

- Settlement còn `PENDING` → chuyển `COMPLETED`. Đúng việc cần làm.
- Người dùng đã bấm thủ công trong lúc chờ, settlement đã `COMPLETED` → rơi vào quy tắc Mục 6.2, không đổi gì.
- Sự kiện vẫn parse không ra → giữ nguyên `processed_at = NULL`, chờ lần sửa sau.

Hai cơ chế đã có từ trước — máy trạng thái và `FOR UPDATE` — gánh trọn phần khó. Nút Xử lý lại chỉ là một vòng lặp gọi lại hàm đã có.

#### Vì sao không tự thử nhiều quy tắc cho tới khi khớp

Cám dỗ: khi quy tắc của một ngân hàng hỏng, thử tất cả quy tắc của mọi ngân hàng xem có cái nào khớp không.

Không làm. Một regex của ngân hàng khác **khớp nhầm** sẽ moi ra một con số sai — rất có thể là số dư thay vì số tiền giao dịch (Mục 2.1.5) — và ghi thẳng vào sổ. Đó đúng là kiểu **sai âm thầm** mà cả tài liệu này tránh. Parse không ra thì dừng lại và gọi người, không đoán.

---

## Mục 11 — Lệch có chủ đích khi triển khai mobile (2026-10-28)

Ghi lại để spec không nói một đằng, mã làm một nẻo. Mỗi dòng là một chỗ mã **không** làm đúng ý
định ban đầu, kèm lý do. Các mục liên quan ở trên **đã sửa theo mã thật** (2026-10-28); bảng này
giữ làm mục lục để biết chỗ nào từng đổi và vì sao.

| # | Spec nói | Mã làm | Vì sao |
|---|---|---|---|
| 1 | Mục 3.3, 3.5: secret và hàng đợi trong `EncryptedSharedPreferences` | SharedPreferences thường; secret, nội dung hàng đợi và mẫu hứng được niêm phong AES-GCM bằng khoá Android Keystore (`SecretBox.kt`) | `androidx.security:security-crypto` bị Google deprecated toàn bộ từ `1.1.0-alpha07` (2025-04-09), khuyên dùng thẳng Android Keystore — [release notes](https://developer.android.com/jetpack/androidx/releases/security) |
| 2 | Mục 3.5: `401 STALE_TIMESTAMP` → ký lại với giờ mới, thử một lần | ~~Không thử lại; bật cờ lệch giờ~~ → **thay bởi Mục 12.3**: lấy giờ server từ header `Date`, ký lại với giờ đã bù, gửi lại ngay | Ký lại bằng giờ máy thì vô ích (giờ máy đang sai); ký lại bằng giờ **server** thì có ích |
| 3 | Mục 3.6: nhật ký có "số tiền, hướng tiền" | Nhật ký có thời điểm, mã tham chiếu, kết quả | Máy không parse (toàn bộ parse ở server); kết quả đã nói hướng: `COMPLETED` = tiền vào, `MARKED_PAID` = tiền ra |
| 4 | Mục 3.6, 10.1: dòng lỗi có nút **Xác nhận thủ công**; màn chi tiết settlement hiện "đã phát hiện chuyển khoản nhưng chưa đồng bộ được" | Dòng lỗi chỉ dẫn bằng chữ: "mở thanh toán đó và bấm Tôi đã chuyển khoản" | Máy chỉ biết mã tham chiếu, không biết settlement nào, nhóm nào — muốn nối phải thêm endpoint tra mã. Đường thủ công vẫn luôn có ở màn chi tiết và màn QR (Mục 9.3) |
| 5 | Mục 3.4: nút mở thẳng màn autostart **theo từng hãng** | Hướng dẫn bằng chữ theo hãng + nút mở màn cài đặt ứng dụng | Intent riêng từng hãng không chuẩn hoá, đổi theo phiên bản ROM; không có máy từng hãng để thử. Spec đã cho phép đường lui này |
| 6 | Mục 3.8: test hàng đợi bằng Dart với `LocalStore` giả | Test bằng Kotlin JVM (`ListenerEngineTest`) với kho và transport giả | Hàng đợi nằm ở Kotlin (QĐ-F′) — test phải ở cùng tầng với mã |
| 7 | Mục 9.1b: quá 2 phút hiện "Đang chờ B xác nhận" **kèm nút nhắc** | Đổi câu chữ theo thời gian; không có nút nhắc | Chưa có kênh đẩy (FCM) để nhắc ai cả |
| 8 | Mục 9.1b: tính "đã ở AWAITING bao lâu" | Tính từ lúc màn QR thấy trạng thái đó lần đầu | Server không trả mốc chuyển trạng thái; màn QR chỉ mở được từ PENDING nên mốc này đủ sát |
| 9 | Mục 9.5: `NotificationManagerCompat.getEnabledListenerPackages()` | Đọc thẳng `Settings.Secure "enabled_notification_listeners"` | Cùng nguồn dữ liệu, không phải thêm `androidx.core` vào classpath ứng dụng |

## Mục 12 — Tự khôi phục sau lỗi, và nhiều tài khoản trên một máy (2026-10-28)

### 12.1 Hai vấn đề

**Một — lỗi sau khi tiền đã chuyển bắt người làm việc máy tự làm được.** Bản trước giữ sự kiện
đúng cách, nhưng ba ca vẫn chờ người bấm:

| Ca | Bản trước | Sau Mục 12 |
|---|---|---|
| Giờ máy lệch (`STALE_TIMESTAMP`) | Người dùng phải tự sửa giờ máy | Máy tự bù theo giờ server (12.3) |
| Khoá chủ đổi (`BAD_SIGNATURE`), server quên thiết bị | Người dùng phải bấm Đăng ký lại | Tự khôi phục khi mở app (12.4) |
| Server sập một buổi | Sau 10 lần **mở app** thì bỏ cuộc hẳn | Không bỏ cuộc, giãn cách tới 60 phút (12.5) |

Những ca **cố ý** vẫn thủ công: thiết bị bị chủ động thu hồi, mã không tồn tại (`404`), tiền về
khi thanh toán đã kết thúc (QĐ-H).

**Hai — hai tài khoản app trên cùng một máy hỏng im lặng.** Kho Kotlin chỉ giữ một bộ khoá, và
đăng xuất không gỡ nó. A bật tính năng rồi đăng xuất, B đăng nhập: máy vẫn ký bằng thiết bị của
A, tiền về cho B bị `409 NOT_OWNER` bỏ đi mà B không hề biết; màn cài đặt còn báo B "Đã đăng ký".
Phải chạy đúng cho **cả** hai ca: một người hai tài khoản, và hai người dùng chung máy.

### 12.2 Một máy, nhiều tài khoản gắn vào

Thiết bị vẫn là **một** danh tính (một `deviceId`, một secret — Kotlin không đổi cách ký). Thêm
bảng ai được gắn vào thiết bị:

```sql
CREATE TABLE listener_device_users (
  device_id uuid NOT NULL REFERENCES listener_devices(id) ON DELETE CASCADE,
  user_id   uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  linked_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (device_id, user_id)
);
-- dữ liệu cũ: mỗi thiết bị gắn đúng người đã đăng ký nó
INSERT INTO listener_device_users (device_id, user_id) SELECT id, user_id FROM listener_devices;
```

`listener_devices.user_id` giữ lại, nghĩa là **người đăng ký đầu tiên**; không còn dùng để kiểm quyền.

**Kiểm chủ đổi** (Mục 4.5): bên kỳ vọng (người nhận với tiền vào, người trả với tiền ra) phải là
**một trong** các tài khoản đã gắn vào thiết bị; tài khoản đó là người thực hiện chuyển trạng
thái. Server tự chọn đúng tài khoản nhờ mã tham chiếu — không cần biết ai đang đăng nhập, nên
vẫn chạy khi app đã tắt (QĐ-F′ giữ nguyên).

| Endpoint (JWT) | Việc |
|---|---|
| `POST /listener-devices {label}` | Như cũ: tạo thiết bị **và gắn** người gọi |
| `GET /listener-devices` | Thiết bị **đã gắn** tài khoản mình |
| `POST /listener-devices/:id/link {timestamp, signature}` | Gắn tài khoản mình vào thiết bị có sẵn. `signature` = HMAC bằng secret thiết bị trên `"<timestamp>.link:<userId>"`, timestamp ±5 phút. Gắn rồi thì gọi lại không sao |
| `DELETE /listener-devices/:id/link` | **Gỡ tài khoản mình** khỏi thiết bị — tài khoản khác không ảnh hưởng |
| `POST /listener-devices/:id/reissue` | Cấp lại secret cho chính thiết bị (12.4). Chỉ khi mình đã gắn và thiết bị chưa bị thu hồi |
| `DELETE /listener-devices/:id` | Thu hồi **cả thiết bị** — mọi tài khoản. Ai đã gắn cũng thu hồi được (mất máy thì ai phát hiện trước bấm trước) |

**Vì sao gắn cần cả JWT lẫn chữ ký máy.** JWT chứng minh *tài khoản đồng ý*; chữ ký chứng minh
*yêu cầu xuất phát từ đúng cái máy giữ secret*. Thiếu chữ ký thì ai biết một `deviceId` cũng gắn
được tài khoản mình vào máy người khác từ xa — rồi mọi thông báo trên máy đó đối soát được cho
họ. Chữ ký gói `userId` trong vùng ký nên không chép được chữ ký của người này để gắn người khác.

**Đăng xuất không gỡ gắn.** Một người hai tài khoản đăng nhập tài khoản phụ thì tiền về tài
khoản chính vẫn được ghi nhận. Muốn gỡ thì bấm "Gỡ tài khoản này khỏi máy".

**Đăng nhập thì tự gắn** *(thêm 2026-11-01)*. Máy đã bật tính năng (có thiết bị, chưa bị thu hồi)
thì đăng nhập thành công là app tự gắn tài khoản đó: lấy `userId` từ phản hồi đăng nhập, Kotlin ký
`link:<userId>`, gọi `POST /listener-devices/:id/link`. Hỏi `GET /listener-devices` trước — server
nói đã gắn rồi thì thôi. Chỉ chạy **lúc đăng nhập**, không chạy mỗi lần mở app: nếu không, nút "Gỡ
tài khoản này khỏi máy" bị gắn lại ngay lần mở sau. Đánh đổi đã chấp nhận: máy dùng chung thì ai
đăng nhập cũng được gắn mà không ai hỏi (coi mỗi điện thoại là của một người); gỡ rồi mà đăng nhập
lại thì lại được gắn.

**Màn cài đặt biết tài khoản hiện tại đã gắn chưa** nhờ Kotlin giữ thêm danh sách tài khoản đã
gắn (Dart cập nhật mỗi lần đăng ký, gắn, gỡ, và mỗi lần mở app đối chiếu với `GET
/listener-devices`). Đã có thiết bị nhưng chưa gắn tài khoản này: hiện *"Máy này đang nghe cho
tài khoản khác"* kèm nút **Gắn tài khoản này** — không phải qua lại màn xin quyền.

**Giới hạn còn lại, nói thẳng.** Hai **người** dùng chung máy: người 1 nhận nhầm tiền mang mã
thanh toán của người 2 (người trả chuyển tay sai số tài khoản nhưng ghi đúng mã) thì thanh toán
của người 2 bị hoàn tất nhầm. Cách chặn là đối chiếu 4 số cuối tài khoản trong thông báo với tài
khoản nhận tiền của người 2 — phụ thuộc định dạng từng ngân hàng, để sau khi có mẫu thật.

#### Luồng một thông báo, và ở đâu biết thông báo thuộc tài khoản nào *(thêm 2026-11-03)*

Viết ra khi phát hiện **nhật ký trên máy dùng chung cho mọi tài khoản gắn vào máy**: mỗi dòng
nhật ký không mang tài khoản nào. Sơ đồ đi trọn một vòng, cả chiều về, và đánh dấu ★ những bước hệ
thống biết được gì về tài khoản. **U:** = thứ đã biết ở bước đó.

```mermaid
flowchart TD
    subgraph PHONE1["📱 Điện thoại · Kotlin"]
        N["Thông báo ngân hàng hiện lên"] --> F{"NotificationFilter<br/>đúng gói ngân hàng<br/>và có mã tham chiếu?"}
        F -->|"không"| DROP["Vứt ngay<br/>không lưu, không gửi, không log"]
        F -->|"có"| Q["Hàng đợi<br/>U: kho có linkedUserIds A, B<br/>nhưng KHÔNG biết thông báo của ai"]
        Q --> POST["POST /payments/bank-notifications<br/>X-Device-Id, X-Timestamp, X-Signature<br/>thân: pkg, rawText, postedAt<br/>KHÔNG có userId"]
    end

    subgraph SERVER["🖥️ Server · NestJS"]
        POST --> L012{"Lớp 0 đến 2<br/>thiết bị, chữ ký, giờ"}
        L012 -->|"hỏng"| R401["401<br/>máy giữ sự kiện, không ghi nhật ký"]
        L012 -->|"qua"| L3{"Lớp 3 · webhook_events<br/>lưu cả refCode<br/>đã xử lý xong chưa?"}
        L3 -->|"rồi"| DUP["200 DUPLICATE<br/>máy không ghi nhật ký"]
        L3 -->|"chưa"| S1["★1 linkedUserIds của thiết bị<br/>U: A, B, mọi tài khoản gắn vào máy"]
        S1 --> P{"Parse số tiền<br/>theo bank_rules"}
        P -->|"lỗi"| S2["★2 PARSE_FAILED, trả 422<br/>U: A, B và refCode"]
        P -->|"được"| I{"payment_intents<br/>theo refCode"}
        I -->|"không có"| S3["★3 UNKNOWN_REF_CODE, trả 404<br/>U: A, B, không có thanh toán"]
        I -->|"có"| O{"findLinkedMember<br/>ai trong A, B là bên kỳ vọng?"}
        O -->|"không ai"| S4["★4 NOT_OWNER, trả 409<br/>U: A, B và hai bên thanh toán"]
        O -->|"tìm được A"| S5["★5 COMPLETED, MARKED_PAID…<br/>trả 200 kèm outcome<br/>U: biết chắc A"]
    end

    subgraph PHONE2["📱 Điện thoại · Kotlin rồi Dart"]
        LOG["LogEntry: at, pkg, refCode, result<br/>KHÔNG có userId"]
        UI["Khối Nhật ký<br/>hiện MỌI dòng của máy"]
        LOG --> UI
    end

    S2 --> LOG
    S3 --> LOG
    S4 --> LOG
    S5 --> LOG
```

| Điểm | Đã biết | Gắn được tài khoản cho dòng nhật ký không |
|---|---|---|
| ★1 | Mọi tài khoản gắn vào máy | Là nguồn chung của các điểm dưới |
| ★2 `PARSE_FAILED` | ★1 và mã tham chiếu (lỗi ở số tiền, không ở mã) | **Có**: tra mã ra thanh toán, lấy giao của "tài khoản trên máy" với "hai bên" |
| ★3 `UNKNOWN_REF_CODE` | Chỉ ★1 | Chỉ khi máy gắn **đúng một** tài khoản |
| ★4 `NOT_OWNER` | ★1 và hai bên thanh toán (đã tra sẵn) | **Thường có**: tài khoản trên máy có thể là bên còn lại. Không là bên nào thì không — đúng dấu hiệu bất thường Mục 6.1 ca 4 |
| ★5 thành công | Tài khoản thực hiện | **Có, chắc chắn** |
| Phía điện thoại | Danh sách tài khoản, không biết thông báo của ai | **Không** — muốn biết phải tra mã ra thanh toán, mà dữ liệu đó chỉ có trên server |

Hệ quả: mọi đường gắn tài khoản cho dòng nhật ký đều phải **đi qua phản hồi của server**.

**✅ Đã chốt và làm (2026-11-03): chỉ dùng mã tham chiếu, không cần biết hướng tiền.**

- **Server** trả `userIds` = người trả và người nhận của thanh toán mà mã trong thông báo tra ra
  (`payment_intents` → `settlements` → `group_members`). Có trong phản hồi 200 (`data.userIds`) và
  phản hồi lỗi 404/409/422 (`details.userIds`). Mã không tra ra thanh toán thì rỗng. **Không lưu
  vào bảng nào** — luôn tính lại được từ `ref_code`; dấu vết lâu dài vẫn là dòng `webhook_events`.
- **Kotlin** lưu `userIds` vào mỗi dòng nhật ký (dòng cũ không có trường này thì rỗng).
- **App** chỉ hiện dòng khi tài khoản đang đăng nhập **nằm trong `userIds`**. Không có ngoại lệ:
  dòng không xác định được chủ — mã không tồn tại, thanh toán không liên quan ai trên máy (★4 kiểu
  máy C), dòng ghi trước bản sửa — **không hiện cho ai**. Lý do: tài khoản không phải người trả
  hay người nhận không có lý do thấy thông tin khoản nợ của người khác; dữ liệu không mất vì vẫn
  nằm trong `webhook_events`.
- Hai bên cùng đăng nhập trên một máy (một người tự trả giữa hai tài khoản) thì cả hai đều thấy —
  đúng, vì dòng đó liên quan cả hai.
- **Đã cân nhắc và bỏ:** tra chủ qua **số tài khoản** in trong thông báo (`TK 03xxx562` so với
  `users.bankAccountNo`). Chỉ thêm được ca mã không tồn tại (hiếm, thường do gõ sai), lại cần thêm
  một regex cho mỗi ngân hàng và không đáng tin với tiền ra (tài khoản nguồn có thể không phải tài
  khoản nhận tiền đã đăng ký).

### 12.3 Tự bù giờ lệch

Khi nhận `401 STALE_TIMESTAMP`, Kotlin đọc header `Date` của chính phản hồi đó (Node gửi kèm
mặc định — [`response.sendDate`](https://nodejs.org/api/http.html#responsesenddate)), lưu
`độ lệch = giờ server − giờ máy`, rồi ký lại với giờ đã bù và gửi lại **ngay một lần**. Mọi lần
ký sau đều cộng độ lệch này. Vẫn hỏng (hoặc phản hồi không có `Date`) thì giữ sự kiện và hiện
cảnh báo bật giờ tự động như cũ.

Lớp 2 không yếu đi: server vẫn chỉ nhận chữ ký trong ±5 phút theo **giờ của server**. Máy chỉ
học giờ của server qua chính kết nối HTTPS tới server đó.

### 12.4 Tự khôi phục danh tính thiết bị

Server tách "không biết thiết bị" khỏi "thiết bị đã bị thu hồi" thành hai mã, vì cách xử lý ngược
nhau:

| Mã | Nguyên nhân | Lần mở app kế tiếp, Dart tự làm |
|---|---|---|
| `BAD_SIGNATURE` | `LISTENER_MASTER_KEY` đổi | `POST /listener-devices/:id/reissue` → secret mới **cho chính thiết bị đó** → giao Kotlin → xả hàng. Mọi tài khoản đã gắn **giữ nguyên** |
| `UNKNOWN_DEVICE` | Server mất dữ liệu thiết bị, hoặc app trỏ sang server có DB khác | Đăng ký thiết bị mới cho tài khoản đang đăng nhập → xả hàng. Tài khoản khác từng gắn phải gắn lại — không tránh được, server đã quên luôn liên kết |
| `DEVICE_REVOKED` | Người dùng **chủ động** thu hồi (mất máy) | **Không làm gì.** Tự đăng ký lại thì kẻ đang cầm máy được mở lại quyền gửi; chỉ người thật bấm nút mới mở lại |

Cấp lại khoá được vì secret là hàm của khoá chủ và `deviceId` (Mục 2.2): đổi khoá chủ thì server
tính ra ngay secret mới cho đúng thiết bị cũ, không cần thiết bị mới. Chỉ tự làm khi đang đăng
nhập hợp lệ, quyền đọc thông báo còn bật, và tài khoản đó đã gắn vào thiết bị.

### 12.5 Không bao giờ bỏ cuộc, có giãn cách

Sửa QĐ-K. Mỗi sự kiện trong hàng đợi nhớ thêm `nextAttemptAt`:

| Lần hỏng thứ | Chờ ít nhất |
|---|---|
| 1 | 1 phút |
| 2 | 2 phút |
| 3 | 4 phút |
| … | nhân đôi |
| 7 trở đi | 60 phút (trần) |

- Đến dịp xả hàng mà chưa tới giờ thì **bỏ qua** sự kiện đó. Đây là lý do thật cần giãn cách: mọi
  việc của listener chạy trên **một** luồng, một lần gửi tới server đang sập có thể treo tới 75 giây
  và làm màn cài đặt quay vòng theo.
- Sự kiện mới chưa hỏng lần nào luôn gửi ngay.
- Đủ 10 lần thì bật `needsAttention` — chỉ để **nhắc** (khung đỏ, nút **Gửi lại ngay** bỏ qua giờ
  chờ, nút **Bỏ**), **không** ngừng thử.
- Sự kiện đã quá 10 lần xếp **cuối** lượt gửi, để một sự kiện hỏng kinh niên (server luôn trả `500`
  với riêng nó) không chặn các sự kiện mới phía sau.
- Gửi thừa vô hại: server chống trùng (lớp 3), và thanh toán người dùng đã tự xác nhận trong lúc
  chờ thì rơi vào quy tắc trạng thái cuối không đổi.

### 12.6 Nhãn bằng chứng cho MARK_PAID và COMPLETE (2026-10-28)

**Vấn đề.** `MARK_PAID` (trục A, PENDING→AWAITING_CONFIRMATION) và `COMPLETE` (trục B,
→COMPLETED) đều có **hai nguồn** đi tới cùng một trạng thái đích — người tự bấm, hoặc Kotlin tự
đọc được thông báo ngân hàng thật — nhưng trước nay không ghi lại chỗ nào là nguồn nào. Cụ thể:
cả A tự bấm "Tôi đã chuyển khoản" lẫn trục A tự phát hiện thông báo trừ tiền đều ghi đúng một dòng
`SETTLEMENT_MARKED_PAID`; cả B tự bấm "Xác nhận đã nhận" lẫn trục B tự phát hiện thông báo cộng
tiền đều ghi đúng một dòng `SETTLEMENT_CONFIRMED`. Mục 9.2 đã viết đúng rằng bằng chứng của trục A
"mạnh hơn" lời khai tự bấm, nhưng không có cột nào lưu lại sự khác biệt đó để tra sau — ví dụ khi
B khiếu nại "chưa nhận được tiền" dù hệ thống đã `COMPLETED`.

**Không chấm điểm số — chỉ một nhãn phân loại.** Theo đúng tinh thần Phụ lục B (hệ thống cố tình
không xây bộ chấm điểm độ khớp giao dịch, vì mã tham chiếu đã định danh duy nhất), đây cũng không
phải chỗ để xây bộ chấm điểm độ tin cậy. Thêm kiểu `SettlementActionSource` (`settlement-rules.ts`):

```ts
export const SETTLEMENT_ACTION_SOURCES = ['USER_CLAIM', 'BANK_NOTIFICATION'] as const;
export type SettlementActionSource = (typeof SETTLEMENT_ACTION_SOURCES)[number];
```

Ghi vào `ledger_entries.after_data.source` — không thêm cột, không migration, chỉ là một chuỗi
trong jsonb đã có sẵn. Mở để thêm giá trị mới sau này (ví dụ phân tích ảnh bill chuyển khoản do
người dùng gửi lên) mà không đụng schema; việc đọc nhãn nào đáng tin hơn nhãn nào là của nơi dùng
tới (ví dụ một màn xử lý khiếu nại sau này), không mã hoá cứng ở tầng ghi.

**Bắt buộc truyền, không suy ra bằng có/không ghi chú.** Trước đây `completeSettlement` và
`markPaidBySystem` nhận một `ledgerNote?` tuỳ chọn; đường thủ công không truyền gì nên `source`
vắng mặt, đường ngân hàng truyền `{ source: 'BANK_NOTIFICATION' }`. "Vắng mặt = thủ công" là chỗ
dễ hỏng âm thầm: một đường tự động mới thêm sau mà quên truyền `ledgerNote` sẽ trông y hệt một
lần người bấm tay. Sửa: `source` thành tham số bắt buộc, có kiểu, trên `completeSettlement`
(`confirm()` truyền `'USER_CLAIM'`, đối soát ngân hàng truyền `'BANK_NOTIFICATION'`);
`markPaidBySystem` tự gắn cứng `'BANK_NOTIFICATION'` (chỗ gọi duy nhất); `applyTransition` (dùng
chung cho `markPaid`/`decline`/`cancel` thủ công) tự gắn cứng `'USER_CLAIM'`.

## Phụ lục A — Khảo sát định dạng thông báo ngân hàng Việt Nam

**Không ngân hàng nào công bố định dạng nội dung thông báo.** Trang chính thức của Techcombank, MB Bank và Vietcombank chỉ hướng dẫn cách *bật* dịch vụ. Ngay cả SePay, dịch vụ thương mại làm đúng việc này, cũng không công khai format.

Hệ quả: **regex phải xây từ mẫu thật nhóm tự hứng trên máy demo.** Đây là việc đầu tiên của kế hoạch triển khai, không phải việc làm sau.

### Package name

| App | Package | Trạng thái |
|---|---|---|
| MB Bank | `com.mbmobile` | Xác nhận qua báo cáo Exodus Privacy lấy từ Google Play |
| VPBank NEO | chưa rõ | Phải lấy từ máy thật bằng `adb shell pm list packages` rồi lọc theo chữ vpbank |

### Các dự án mã nguồn mở Việt Nam đã làm mô hình này

| Dự án | Ngân hàng đã parse |
|---|---|
| [ezFlowMoney](https://github.com/thhongphuc/ezFlowMoney) | VCB Digibank, Techcombank, MBBank, ACB ONE, BIDV SmartBanking, VPBank |
| [TingPay](https://github.com/HUYJSC/tingpay-platform) | MB Bank, Vietcombank và nhiều bank khác, có VietQR và tự đối soát |
| [CashflowTracking](https://github.com/dinhnguyen888/CashflowTracking) | Sacombank, Vietcombank, MB Bank, Techcombank |
| [Smart Finance](https://github.com/UriShaw/smart-finance) | Flutter và Supabase, có công cụ test parser trên mẫu |
| [Salaria](https://github.com/dynavv/salaria) | Listener, hàng đợi Room, regex kèm LLM |

---

## Phụ lục B — Vì sao bỏ bộ chấm điểm tin cậy của bài báo

Bài báo xây bộ chấm điểm bảy tầng (số tiền 0.40, hướng tiền 0.20, bên đối tác 0.15, mã tham chiếu 0.15, số tài khoản 0.10) rồi chia ba ngưỡng xử lý. Lý do: họ parse giao dịch **bất kỳ**, nên phải đoán xem giao dịch này là gì và của ai.

Ta không cần. **Mã tham chiếu là do hệ thống ta sinh ra**, nằm sẵn trong ô nội dung của mã VietQR, nên nó định danh duy nhất một `payment_intent`. Không cần đoán bên đối tác, không cần bốn số cuối, không cần ngưỡng.

Còn lại đúng một so sánh — số tiền thực nhận với số tiền kỳ vọng — và Mục 7.5 của spec hệ thống đã có sẵn quy tắc cho nó: *"luôn ghi nhận đúng số tiền thực nhận; chuyển thiếu thì phần còn lại vẫn nằm trong số dư, chuyển thừa thì số dư đảo chiều"*. Không có ca ngoại lệ nào cần tới ngưỡng tin cậy.

Hộp thư "xem lại" của bài báo cũng bị bỏ: thông báo có tiền vào nhưng không tìm thấy mã sẽ rơi về **luồng xác nhận hai bước đã có sẵn** (`AWAITING_CONFIRMATION`, Mục 9.3). Tệ nhất thì hệ thống lùi về đúng hành vi hiện tại.

---

## Phụ lục C — Mã tham chiếu phải sống sót qua ba hệ thống

Mã đi qua: ứng dụng ngân hàng của người trả, rồi liên ngân hàng, rồi thông báo của ngân hàng người nhận. Trên đường đó nó bị biến dạng:

| Biến dạng | Hệ quả thiết kế |
|---|---|
| Ứng dụng ngân hàng cho **sửa** ô nội dung sau khi quét | Không giả định mã luôn nguyên vẹn, phải có đường lui |
| Ngân hàng **chèn thêm** tên người gửi, ví dụ `NGUYEN VAN A chuyen tien BTL7K3M4X` | Tìm mã **ở bất kỳ đâu** trong chuỗi, không neo đầu cuối |
| Ngân hàng **bỏ dấu, viết hoa**, đôi khi **cắt đuôi** nội dung | Mã phải ngắn, chỉ chữ in và số, và đặt **ở đầu** ô nội dung |

**Định dạng chốt:** `BTL` cộng 6 ký tự Crockford Base32 (bỏ `I`, `O`, `U`, `L` để không nhầm với `1`, `0`, `5`), tổng 9 ký tự.

**Mẫu nhận dạng:** `\bBTL[0-9A-HJKMNP-TV-Z]{6}\b` — bản trước viết `J-N`, lọt chữ `L` trái chính định nghĩa ở dòng trên. Mã nguồn dùng hằng `REFERENCE_CODE_PATTERN` trong `reference-code.ts`.
