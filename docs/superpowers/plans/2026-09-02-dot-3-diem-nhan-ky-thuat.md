# Đợt 3 — Điểm nhấn kỹ thuật

**Thời lượng:** Tuần 9 đến tuần 12 · **Khối lượng:** ~52 ngày công · **Số gói:** 11
**Tổng quan và quy ước:** [phan-cong-tong-quan.md](2026-09-02-phan-cong-tong-quan.md)
**Đặc tả nguồn:** [design spec](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) — Mục 7.5, 7.6, 7.7, 7.14, 8.2, 9.2

---

## Mục tiêu của đợt

Đây là đợt chứa **hai hạng mục ghi điểm cao nhất của đồ án**, và đặc tả cố ý tách chúng thành hai nhánh chạy song song để không tranh nhau thời gian:

- **Nhánh backend** — cổng thanh toán giả và webhook có ba lớp phòng vệ. Đặc tả gọi đây là "hạng mục có giá trị kỹ thuật cao nhất" ở Mục 9.2.
- **Nhánh mobile** — hoạt động khi mất kết nối. Đặc tả gọi đây là "điểm nhấn kỹ thuật phía mobile" và là kịch bản demo gây ấn tượng nhất, đúng trọng tâm môn Lập trình di động.

**Ràng buộc gán người bắt buộc.** Hai nhánh này **không được giao cho cùng một người**. Chúng diễn ra cùng lúc và mỗi nhánh đều là công việc toàn thời gian.

### Điều kiện tiên quyết

Nhánh mobile **không được mở** nếu G2-12 (tài liệu quyết định kiến trúc ngoại tuyến) chưa được cả nhóm thông qua. Đặc tả yêu cầu chốt cách xử lý xung đột trước khi viết dòng mã đầu tiên. Nếu tới đầu Đợt 3 mà tài liệu chưa xong, việc đầu tiên là hoàn thành nó, không phải bắt đầu code.

---

## Nhánh Backend — Thanh toán và hàng đợi

### G3-1 · Mock Payment Gateway

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-2 (cần thông tin tài khoản nhận tiền), G1-6 |
| **Chặn** | G3-2, G3-9 |
| **Ước lượng** | 6 ngày công |

**Mục tiêu.** Một service NestJS nhỏ, **tách riêng khỏi API chính**, đóng vai trò ngân hàng giả lập. Theo QĐ-5, cách này cho phép trình diễn trọn vẹn kiến trúc webhook mà không phụ thuộc dịch vụ bên thứ ba và không xử lý tiền thật.

**Phạm vi file (sở hữu độc quyền).** `mock-gateway/**` — dự án NestJS riêng, `package.json` riêng, cổng riêng (đề nghị 3001), thêm một service vào `docker-compose.yml`

**Giao diện công khai.**

```
POST /gateway/transactions   { referenceCode, expectedAmount, payeeAccount, callbackUrl }
                             -> { transactionId, vietQrString, qrImageUrl }
GET  /gateway/simulator                    -> trang web mô phỏng ứng dụng ngân hàng
POST /gateway/simulator/:txId/confirm  { actualAmount }   -> gửi webhook về API chính
POST /gateway/simulator/:txId/resend                      -> gửi lại chính webhook đó
GET  /gateway/transactions/:txId                          -> trạng thái và lịch sử webhook đã gửi
```

**Bốn yêu cầu theo Mục 8.2:**

1. Nhận yêu cầu tạo giao dịch từ API chính, trả về **mã QR theo chuẩn VietQR** chứa mã tham chiếu duy nhất.
2. Có **giao diện web đơn giản mô phỏng ứng dụng ngân hàng**, cho người demo bấm "Xác nhận đã chuyển" và **nhập số tiền tùy ý** — để trình diễn cả trường hợp chuyển sai số tiền.
3. Gửi webhook về API chính kèm **chữ ký HMAC-SHA256**, **khóa chống trùng** và **dấu thời gian**.
4. **Gửi lại webhook nhiều lần theo yêu cầu**, để chứng minh hệ thống chống xử lý trùng đúng cách.

**Định dạng webhook phải chốt và ghi vào `contracts/webhook.md`:**

```
POST {callbackUrl}
X-Signature: <hex của HMAC-SHA256(body, sharedSecret)>
X-Idempotency-Key: <uuid, GIỮ NGUYÊN khi gửi lại cùng một giao dịch>
X-Timestamp: <epoch giây>

{ "referenceCode": "...", "actualAmount": "95000", "transactionId": "...", "paidAt": "..." }
```

Điểm dễ sai nhất: khi bấm "gửi lại", **khóa chống trùng phải giữ nguyên** chứ không sinh mới. Sinh khóa mới thì API chính sẽ coi đó là một lần chuyển tiền thứ hai và ghi nhận hai lần — đúng bằng lỗi mà cơ chế này sinh ra để chống.

**Về chuẩn VietQR.** Sinh chuỗi theo định dạng EMVCo có trường mã tham chiếu. Không cần chuỗi quét được bằng ứng dụng ngân hàng thật (đây là cổng giả), nhưng nên đúng cấu trúc để trình bày trong báo cáo.

**Không thuộc gói này.** Không nhận và xử lý webhook (G3-2). Không đụng tới `backend/src/`.

**Kiểm thử bắt buộc.**

- Tạo giao dịch → chuỗi VietQR chứa đúng mã tham chiếu
- Xác nhận với số tiền khác số dự kiến → webhook mang **số tiền thực nhập**, không phải số dự kiến
- Gửi lại webhook → khóa chống trùng **giống hệt** lần đầu, dấu thời gian cũng giữ nguyên
- Chữ ký HMAC tính đúng trên đúng phần thân yêu cầu, xác minh lại được bằng cùng khóa bí mật

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Trang mô phỏng ngân hàng dùng được bằng chuột trong buổi demo, không cần gõ lệnh curl
- [ ] `docker compose up` khởi động cả cổng giả
- [ ] `contracts/webhook.md` đã viết và đã thống nhất với người làm G3-2

---

### G3-2 · Nhận webhook và đối soát thanh toán

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-6, G3-1 |
| **Chặn** | G3-9, G3-11 |
| **Ước lượng** | 6 ngày công |

**Mục tiêu.** Cài đặt luồng ở Mục 9.2 của đặc tả: tạo yêu cầu thanh toán, nhận webhook, kiểm ba lớp phòng vệ, đối soát và cập nhật.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/payments/**`

**Giao diện công khai.**

```
POST /groups/:id/settlements/intent  { toMemberId, amount }
     -> { settlementId, referenceCode, vietQrString, qrImageUrl, expiresAt }
POST /webhooks/payment                              [@Public()]
GET  /settlements/:id/payment-status                -> để mobile hỏi trạng thái
```

**Quy tắc phải thực thi.** QT-11, QT-12, QT-13.

**Ba lớp phòng vệ, kiểm theo đúng thứ tự này** (Mục 9.2). Thứ tự quan trọng: kiểm chữ ký trước để không tốn công xử lý phần thân giả mạo.

1. **Chữ ký HMAC-SHA256.** Tính lại trên phần thân **thô** nhận được, so bằng hàm so sánh chống tấn công thời gian. Sai chữ ký → `401`, ghi log cảnh báo, không thay đổi dữ liệu (QT-11).
2. **Dấu thời gian.** Quá cũ so với hiện tại (đề nghị ngưỡng 5 phút) → coi là phát lại, từ chối.
3. **Khóa chống trùng.** Đã xử lý rồi → trả `200 OK` và **bỏ qua, không ghi trùng** (QT-12). Trả 200 chứ không phải lỗi, vì cổng thanh toán đang thử lại và ta muốn nó dừng thử.

**Điểm dễ sai về chữ ký.** NestJS mặc định phân tích JSON trước khi controller chạy, nên khi tính lại HMAC ta không còn phần thân thô mà chỉ có đối tượng đã phân tích. Nối chuỗi lại từ đối tượng sẽ ra bytes khác và chữ ký luôn sai. Phải cấu hình giữ lại phần thân thô cho riêng route webhook — dùng `rawBody: true` của NestJS hoặc một middleware riêng.

**Điểm dễ sai về chống trùng.** Khóa chống trùng phải ghi vào cơ sở dữ liệu có **ràng buộc duy nhất**, trong **cùng transaction** với việc cập nhật thanh toán. Kiểm trước rồi ghi sau ở hai bước tách rời sẽ để lọt khi hai webhook về cùng lúc.

**Xử lý chuyển sai số tiền** (Mục 7.5 và QT-13). Hệ thống luôn ghi nhận **đúng số tiền thực nhận** từ webhook, không giả định người dùng chuyển đúng. Chuyển thiếu thì phần còn lại vẫn nằm trong số dư; chuyển thừa thì số dư đảo chiều. Không có trường hợp ngoại lệ nào cần xử lý riêng vì số dư tự phản ánh đúng thực tế. Cụ thể: gọi `completeSettlement(settlementId, actualAmount, manager)` của G1-6 với số tiền từ webhook.

**Đường lui.** Nếu webhook không về sau 10 phút, người nhận vẫn xác nhận thủ công được bằng đường của G1-6. Đường lui này luôn tồn tại song song, đặc tả ghi rõ ở Mục 7.5 — kịch bản demo không được phụ thuộc hoàn toàn vào webhook.

**Không thuộc gói này.** Không sửa logic hoàn tất thanh toán và khóa khoản chi — tái dùng `completeSettlement` của G1-6.

**Kiểm thử bắt buộc.** Phần lớn do **G3-11 viết, không phải người làm gói này viết**. Người làm gói tự viết ca đường thuận.

**Xong khi.**

- [ ] Bộ kiểm thử của G3-11 xanh
- [ ] Phần thân thô giữ được cho route webhook, chữ ký xác minh đúng
- [ ] Khóa chống trùng có ràng buộc duy nhất ở cơ sở dữ liệu, ghi trong cùng transaction
- [ ] Log webhook đầy đủ theo yêu cầu Mục 11: "ghi log riêng cho mọi webhook nhận được", nhưng **không ghi chữ ký vào log**
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G3-3 · Hàng đợi và worker thông báo

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-4 (cấu hình BullMQ) |
| **Chặn** | G3-4, G3-5, G3-10 |
| **Ước lượng** | 7 ngày công |

**Mục tiêu.** Worker nền xử lý job từ hàng đợi Redis: gửi thông báo đẩy và email. Đây là phần thể hiện kiến thức hàng đợi và xử lý bất đồng bộ mà QĐ-6 nhắm tới.

Từ Đợt 1 tới giờ, các module đã đẩy job vào hàng đợi nhưng chưa ai xử lý. Gói này lấp chỗ đó.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/notifications/worker/**`, `backend/src/modules/notifications/channels/**`, `backend/src/worker.main.ts`

**Giao diện công khai.**

```ts
// Module khác chỉ gọi hàm này, không biết gì về BullMQ
export class NotificationDispatcher {
  enqueue(job: {
    type: NotificationType;
    recipientUserIds: string[];
    payload: Record<string, unknown>;
    groupId?: string;
  }): Promise<void>;
}

// Kênh gửi, cài đặt riêng từng loại
export interface NotificationChannel {
  send(recipient: User, notification: RenderedNotification): Promise<void>;
}
```

**Các sự kiện phát sinh thông báo** (Mục 7.7): lời mời kết bạn; được thêm vào nhóm; có khoản chi mới liên quan tới mình; **có người ghi nhận mình đã trả tiền**; nhắc nợ; thanh toán được xác nhận; chi tiêu định kỳ đến hạn.

**Hai kênh gửi:**

- **Email qua SMTP** — kênh chính, làm trước. Dùng một dịch vụ SMTP thử nghiệm (Mailhog trong `docker-compose.yml`, hoặc Ethereal) để demo mà không gửi thư thật.
- **Thông báo đẩy qua Firebase Cloud Messaging** — đặc tả ghi rõ đây là hạng mục **tùy chọn nếu đủ thời gian**. Thiết kế `NotificationChannel` sao cho thêm FCM sau không phải sửa gì khác.

**Yêu cầu về tính sẵn sàng** (Mục 11). Lỗi thông báo **không được làm hỏng chức năng lõi**. Worker chết thì job vẫn nằm trong hàng đợi và được xử lý lại khi worker sống lại. Cụ thể:

- Job thất bại thì thử lại có giãn cách tăng dần, tối đa 3 lần, rồi chuyển vào hàng đợi thất bại thay vì mất hẳn.
- Worker chạy như **tiến trình riêng** (`worker.main.ts`), không chạy chung tiến trình với API. Đây là điều kiện để chứng minh được đặc tính trên khi demo: tắt worker, tạo vài khoản chi, bật worker lại, thông báo vẫn tới.

**Giám sát** (Mục 11): endpoint kiểm tra sức khỏe cho worker, và số liệu độ dài hàng đợi cùng số job thất bại — cung cấp cho `GET /admin/queues` của G2-7.

**Không thuộc gói này.** Không làm cấu hình bật tắt thông báo và nhắc nợ (G3-4). Không làm phía mobile (G3-10).

**Kiểm thử bắt buộc.**

- Đẩy job rồi tắt worker rồi bật lại → job vẫn được xử lý, không mất
- Job thất bại 3 lần → vào hàng đợi thất bại, không thử lại vô hạn
- Kênh email ném lỗi → khoản chi vẫn được tạo bình thường, API vẫn trả 201
- Endpoint sức khỏe của worker trả đúng trạng thái kết nối Redis
- Số liệu độ dài hàng đợi khớp thực tế

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] Worker chạy như tiến trình riêng, có lệnh khởi động riêng trong `package.json`
- [ ] Đã demo được kịch bản tắt worker rồi bật lại
- [ ] Mọi loại thông báo ở Mục 7.7 đều có mẫu email

---

### G3-4 · Cấu hình thông báo và nhắc nợ

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G3-3 |
| **Chặn** | G3-10 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Cho người dùng bật tắt từng loại thông báo, và cài đặt chức năng nhắc nợ có giới hạn tần suất.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/notifications/preferences/**`, `backend/src/modules/notifications/reminders/**`

**Giao diện công khai.**

```
GET  /users/me/notification-preferences   -> [{ type, emailEnabled, pushEnabled }]
PUT  /users/me/notification-preferences   { preferences }
POST /groups/:id/remind    { toMemberId }  -> nhắc một người trả nợ
PUT  /users/me/devices     { fcmToken, platform }   -> đăng ký thiết bị nhận push
```

**Quy tắc phải thực thi.** QT-15 — nhắc nợ giới hạn **một lần mỗi ngày cho mỗi cặp người**.

**Vì sao giới hạn tần suất là bắt buộc.** Đặc tả ghi rõ ở Mục 7.7: để tránh biến ứng dụng thành công cụ làm phiền. Đây không phải chi tiết kỹ thuật mà là một quyết định sản phẩm — nêu ra khi bảo vệ là điểm cộng.

**Cách cài đặt giới hạn.** Khóa Redis `reminder:{groupId}:{fromMemberId}:{toMemberId}` với TTL tới cuối ngày. Đã có khóa thì trả `429` kèm thông điệp cho biết khi nào nhắc lại được. Đặt theo cặp người **trong một nhóm** hay theo cặp người **toàn hệ thống** là quyết định của người làm gói — đặc tả nói "mỗi cặp người", nên toàn hệ thống là cách đọc sát hơn; ghi lý do vào mã.

**Về tôn trọng cấu hình.** Worker của G3-3 phải kiểm cấu hình trước khi gửi. Người đã tắt loại thông báo nào thì không nhận loại đó — kể cả job đã nằm sẵn trong hàng đợi từ trước khi họ tắt.

**Kiểm thử bắt buộc.**

- Nhắc nợ hai lần trong ngày cho cùng một cặp → lần thứ hai bị từ chối với 429
- Nhắc nợ cùng người ở hai nhóm khác nhau → hành vi khớp với quyết định đã ghi trong mã
- Tắt thông báo email loại "khoản chi mới" → worker không gửi email loại đó nữa
- Nhắc người không nợ mình → từ chối
- Cấu hình mặc định khi người dùng chưa từng đặt → mọi loại đều bật

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] Worker của G3-3 đã kiểm cấu hình trước khi gửi
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G3-5 · Chi tiêu định kỳ

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-4, G3-3 |
| **Chặn** | Không |
| **Ước lượng** | 6 ngày công |
| **Ghi chú** | Cắt được, ưu tiên cắt số 5 — nhưng cắt sẽ mất kịch bản demo số 2 |

**Mục tiêu.** Quy tắc chi tiêu định kỳ cho các dịch vụ lặp lại như tiền mạng, tiền nước, tiền nhà, với hai chế độ vận hành.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/recurring/**`

**Giao diện công khai.**

```
POST   /groups/:id/recurring-rules   [OWNER]
       { description, amount?, category, cadence, paidByMemberId,
         defaultSplit, requiresConfirmation, nextRunAt }
GET    /groups/:id/recurring-rules
PATCH  /recurring-rules/:id          [OWNER]
DELETE /recurring-rules/:id          [OWNER]
GET    /recurring-rules/pending                       -> các lần chạy đang chờ mình xác nhận
POST   /recurring-runs/:id/confirm   { amount }       -> nhập số tiền thực rồi sinh khoản chi
POST   /recurring-runs/:id/skip                       -> bỏ qua kỳ này
```

**Điểm mấu chốt của tính năng này** (Mục 7.6): **số tiền của nhiều dịch vụ thay đổi theo tháng** — tiền điện, tiền nước. Do đó có hai chế độ:

- **Cần xác nhận** (mặc định cho dịch vụ biến động): đến hạn, hệ thống nhắc người phụ trách nhập số tiền thực. **Chỉ khi xác nhận xong mới sinh khoản chi và tính công nợ.** Trước đó không có gì ảnh hưởng tới số dư.
- **Tự động** (cho dịch vụ cố định như tiền nhà, tiền mạng): đến hạn, hệ thống tự sinh khoản chi với số tiền đã định và thông báo cho cả nhóm.

Ứng dụng đăng ký token thiết bị bằng `POST /users/me/push-tokens` sau khi được người dùng cấp quyền; token được gỡ bằng `DELETE /users/me/push-tokens` khi đăng xuất. Backend gửi FCM cho người phụ trách của kỳ chờ và đánh dấu đã gửi trong DB; cấu hình backend bằng `FIREBASE_PROJECT_ID` cùng Application Default Credentials (`GOOGLE_APPLICATION_CREDENTIALS`), không lưu khóa dịch vụ trong repository.

**Bộ lập lịch.** NestJS Cron quét quy tắc mỗi phút và quét bù ngay khi backend khởi động. Khóa dòng quy tắc trong transaction và ràng buộc duy nhất trên cặp `(ruleId, periodKey)` ngăn hai instance sinh trùng một kỳ. Ba điểm phải xử lý:

1. **Không sinh trùng.** Scheduler chạy hai lần hoặc chạy lại sau khi chết không được sinh hai khoản chi cho cùng một kỳ. Dùng khóa dòng trong transaction và ràng buộc duy nhất trên cặp `(ruleId, periodKey)`.
2. **Múi giờ.** "Ngày 5 hàng tháng" tính theo giờ Việt Nam, không theo UTC.
3. **Kỳ bị bỏ lỡ.** Khi backend chạy lại, chỉ sinh kỳ gần nhất đã đến hạn và bỏ qua các kỳ cũ hơn; cách này tránh ghi hàng loạt khoản chi bất ngờ cho khoảng thời gian hệ thống ngừng hoạt động.

**Không thuộc gói này.** Không tự cài đặt lại logic tạo khoản chi — gọi service của G1-4.

**Kiểm thử bắt buộc.**

- Chế độ cần xác nhận: đến hạn → sinh bản ghi chờ và job nhắc, **không** sinh khoản chi, số dư không đổi
- Xác nhận với số tiền thực → sinh khoản chi đúng, chia theo cách mặc định của quy tắc
- Chế độ tự động: đến hạn → sinh khoản chi ngay và thông báo cả nhóm
- Chạy bộ lập lịch hai lần cho cùng một kỳ → chỉ sinh **một** khoản chi
- Kỳ bị bỏ lỡ do hệ thống tắt → hành vi khớp với quyết định đã ghi trong mã
- `MEMBER` thường tạo quy tắc định kỳ → 403

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Kịch bản demo số 2 chạy được: nhóm ở trọ với chi tiêu định kỳ tiền điện cần xác nhận số tiền
- [ ] Có thể tua nhanh thời gian trong môi trường phát triển để demo mà không phải đợi tới hạn thật
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

## Nhánh Mobile — Hoạt động ngoại tuyến

> **Không mở nhánh này nếu G2-12 chưa được thông qua.** Ba gói dưới đây cài đặt đúng những gì tài liệu đó đã chốt; nếu chưa chốt thì việc đầu tiên là hoàn thành nó.

### G3-6 · Kho dữ liệu cục bộ và đọc ngoại tuyến

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | **G2-12**, G1-10, G1-11, G1-12 |
| **Chặn** | G3-7, G3-8 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Yêu cầu số 1 của Mục 7.14: **xem được dữ liệu đã tải trước đó khi không có mạng** — danh sách nhóm, khoản chi, số dư gần nhất.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/core/offline/storage/**`, `mobile/lib/core/offline/cache/**`

**Nội dung.**

- Cài đặt kho cục bộ theo đúng công nghệ đã chốt ở G2-12, với cấu trúc bảng đã phác trong tài liệu đó.
- Tầng repository đọc: có mạng thì gọi API rồi lưu vào kho; mất mạng thì đọc từ kho.
- Phát hiện trạng thái mạng và phát ra cho toàn ứng dụng.
- Thanh báo ngoại tuyến hiển thị ở đầu màn hình khi mất mạng, kèm thời điểm đồng bộ gần nhất.

**Yêu cầu bắt buộc về tính đúng đắn** (Mục 7.14). Số dư hiển thị lúc ngoại tuyến là **giá trị tạm tính tại thiết bị**, và **giao diện phải nói rõ điều đó**. Máy chủ vẫn là nguồn sự thật duy nhất. Cụ thể: màn hình số dư khi ngoại tuyến hiển thị nhãn "số liệu tạm tính, chưa đồng bộ" chứ không hiển thị con số trần như lúc trực tuyến.

**Không thuộc gói này.** Không làm hàng đợi ghi (G3-7). Không xử lý xung đột (G3-8).

**Kiểm thử bắt buộc.**

- Tải dữ liệu khi có mạng, tắt mạng, mở lại ứng dụng → vẫn xem được nhóm, khoản chi, số dư
- Màn hình số dư khi ngoại tuyến có nhãn tạm tính
- Kho cục bộ trống và không có mạng → hiện trạng thái rỗng có ý nghĩa, không hiện màn hình lỗi trắng
- Chuyển từ ngoại tuyến sang trực tuyến → dữ liệu tự làm mới

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Thử bằng **chế độ máy bay trên thiết bị thật**, không chỉ bằng mock trong test
- [ ] Cấu trúc kho khớp với bản phác ở G2-12

---

### G3-7 · Hàng đợi thao tác và đồng bộ

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G3-6 |
| **Chặn** | G3-8 |
| **Ước lượng** | 6 ngày công |

**Mục tiêu.** Yêu cầu số 2, 3 và 5 của Mục 7.14: **tạo được khoản chi mới khi không có mạng**, tự động đồng bộ khi có mạng trở lại, và **không gửi trùng** khi ứng dụng bị đóng và mở lại giữa chừng.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/core/offline/queue/**`, `mobile/lib/core/offline/sync/**`

**Nội dung.**

- Hàng đợi thao tác chờ gửi, **lưu bền trên đĩa** chứ không giữ trong bộ nhớ — đây là điều kiện để yêu cầu số 5 thành hiện thực.
- Mỗi thao tác mang một **khóa chống trùng** sinh tại thiết bị lúc tạo, không sinh lúc gửi (QT-23). Sinh lúc gửi thì gửi lại lần hai sẽ ra khóa khác và server ghi hai bản ghi.
- Tự động gửi khi phát hiện có mạng trở lại, **không cần người dùng thao tác gì thêm** (yêu cầu số 3).
- Gửi theo thứ tự, dừng lại khi gặp lỗi không tự phục hồi được và chuyển sang G3-8 xử lý.
- Khoản chi tạo lúc ngoại tuyến hiển thị ngay trong danh sách kèm dấu hiệu chờ đồng bộ (yêu cầu số 2), và tham gia vào số dư tạm tính tại thiết bị.

**Quy tắc phải thực thi.** QT-22, QT-23.

**QT-22 phải cài ở giao diện, rõ ràng.** Tuyệt đối không cho phép **tạo thanh toán** khi đang ngoại tuyến. Lý do ở Mục 7.14: thanh toán phụ thuộc vào số dư của cả nhóm tại thời điểm thực, mà thiết bị ngoại tuyến không thể biết người khác vừa làm gì. Nút thanh toán bị vô hiệu kèm giải thích, chứ không phải để bấm được rồi báo lỗi sau.

**Phía máy chủ cần gì.** API phải chấp nhận header `Idempotency-Key` trên các endpoint ghi và trả về đúng kết quả cũ khi nhận lại cùng khóa. G0-3 đã khai header này trong hợp đồng từ Đợt 0; nếu backend chưa cài đặt, mở issue cho gói tương ứng — đây là công việc nhỏ nhưng phải làm, không được bỏ qua.

**Kiểm thử bắt buộc.**

- Tạo khoản chi lúc ngoại tuyến → hiện ngay trong danh sách với dấu hiệu chờ đồng bộ
- Có mạng trở lại → tự gửi lên, không cần bấm gì
- Tạo hai khoản chi ngoại tuyến, **buộc đóng ứng dụng**, mở lại, bật mạng → cả hai được gửi, mỗi cái đúng **một** lần
- Gửi lại cùng một thao tác hai lần với cùng khóa chống trùng → server chỉ ghi một bản ghi (ca Tầng 2 của đặc tả)
- Nút thanh toán bị vô hiệu khi ngoại tuyến, kèm giải thích

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] Ca "buộc đóng ứng dụng" đã thử **thủ công trên thiết bị thật**, không chỉ trong test
- [ ] Khóa chống trùng sinh lúc tạo thao tác, đã kiểm bằng cách đọc mã
- [ ] Backend đã xác nhận có xử lý header `Idempotency-Key`

---

### G3-8 · Xử lý xung đột và chỉ báo trạng thái đồng bộ

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G3-7 |
| **Chặn** | Không |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Yêu cầu số 4 của Mục 7.14 — **người dùng luôn nhìn thấy rõ dữ liệu nào đã đồng bộ và dữ liệu nào còn đang chờ** — cộng với việc cài đặt cách xử lý xung đột đã chốt ở G2-12.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/core/offline/conflict/**`, `mobile/lib/features/sync/**`

**Nội dung.**

- Chỉ báo trạng thái trên từng bản ghi: đã đồng bộ, đang chờ, đang gửi, xung đột.
- Một màn hình "trạng thái đồng bộ" liệt kê mọi thao tác đang chờ và mọi xung đột chưa giải quyết, có nút thử lại.
- Xử lý ba tình huống xung đột theo đúng cách đã chốt ở G2-12:
  - Khoản chi đã bị khóa trên máy chủ trong lúc thiết bị mất mạng (QT-05)
  - Số phiên bản đã đổi vì người khác sửa trước (QT-19)
  - Nhóm đã phát sinh thanh toán hoàn tất trong lúc thiết bị ngoại tuyến
- Mỗi tình huống hiển thị một thông điệp cho người dùng hiểu chuyện gì đã xảy ra và làm gì tiếp — không hiện mã lỗi trần.

**Nguyên tắc.** Không tự động ghi đè, không tự động bỏ qua. Xung đột dữ liệu tài chính phải để người dùng quyết định, và mọi quyết định đó đều đi qua các quy tắc nghiệp vụ bình thường của máy chủ.

**Kiểm thử bắt buộc.**

- Sửa khoản chi lúc ngoại tuyến, khoản chi bị khóa trên máy chủ, lên mạng → hiện xung đột với thông điệp dễ hiểu và lối đi tiếp
- Xung đột phiên bản → hiện dữ liệu hiện tại của máy chủ để người dùng đối chiếu
- Màn hình trạng thái đồng bộ liệt kê đúng số thao tác đang chờ
- Giải quyết xung đột xong → thao tác rời khỏi hàng đợi

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Ba tình huống xung đột ở G2-12 đều có cài đặt và thông điệp cụ thể
- [ ] Không có đường nào tự động ghi đè dữ liệu máy chủ

---

### G3-9 · Thanh toán bằng mã QR (giao diện)

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-12, G3-1, G3-2 |
| **Chặn** | Không |
| **Ước lượng** | 3 ngày công |

**Mục tiêu.** Luồng thanh toán tự động phía người dùng: bấm thanh toán, hiện mã QR, chờ webhook về, cập nhật kết quả.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/payments/**`

**Nội dung.**

- Bấm thanh toán từ danh sách gợi ý → gọi `POST /settlements/intent` → hiện mã QR toàn màn hình kèm số tiền và tên người nhận.
- Màn hình chờ có đồng hồ đếm ngược, hỏi trạng thái định kỳ.
- Webhook về → hiện màn hình thành công, kèm **số tiền thực nhận** nếu khác số dự kiến, và số dư mới sau giao dịch.
- **Sau 10 phút không thấy webhook** → hiện nút "Chuyển sang xác nhận thủ công", dẫn về luồng của G1-12. Đây là đường lui bắt buộc theo Mục 7.5 và Mục 9.2.
- Người nhận cấu hình tài khoản nhận tiền trong màn hình hồ sơ, vì mã QR sinh theo tài khoản do họ cấu hình.

**Kiểm thử bắt buộc.**

- Widget test: màn hình QR hiển thị đúng số tiền và tên người nhận
- Webhook báo số tiền khác dự kiến → màn hình thành công nêu rõ số thực nhận và phần còn lại trong số dư
- Quá 10 phút → hiện lối đi sang xác nhận thủ công
- Người nhận chưa cấu hình tài khoản → chặn từ đầu với thông báo rõ ràng, không hiện QR rỗng

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Kịch bản demo số 3 chạy được đầu-cuối trên thiết bị thật: thanh toán qua webhook thành công, và thanh toán chuyển thiếu tiền

---

### G3-10 · Thông báo đẩy trên thiết bị — **cắt được, ưu tiên cắt số 2**

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G3-3, G3-4 |
| **Chặn** | Không |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Nhận thông báo đẩy qua Firebase Cloud Messaging và màn hình cấu hình bật tắt từng loại.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/core/push/**`

**Nội dung.** Xin quyền thông báo; đăng ký token FCM lên máy chủ qua `PUT /users/me/devices`; xử lý thông báo khi ứng dụng đang mở, đang chạy nền, và đã tắt; bấm vào thông báo mở đúng màn hình liên quan; màn hình cấu hình bật tắt từng loại thông báo.

**Đặc tả ghi rõ đây là hạng mục tùy chọn.** Nếu cắt, màn hình cấu hình thông báo vẫn nên giữ lại cho phần email — nó chỉ mất các ô bật tắt push.

**Kiểm thử bắt buộc.** Widget test cho màn hình cấu hình; kiểm thủ công trên thiết bị thật cho ba trạng thái ứng dụng.

**Xong khi.**

- [ ] Nhận được thông báo đẩy trên thiết bị Android thật ở cả ba trạng thái
- [ ] Bấm thông báo mở đúng màn hình
- [ ] Tắt một loại thông báo trong cấu hình → không nhận loại đó nữa

---

## Làn Kiểm thử

### G3-11 · Kiểm thử tích hợp webhook

| | |
|---|---|
| **Làn** | Kiểm thử |
| **Phụ thuộc** | G3-1, G3-2 |
| **Chặn** | Cổng nghiệm thu Đợt 3 |
| **Ước lượng** | 2 ngày công |

**Ràng buộc gán người bắt buộc.** Phải do người khác với người viết G3-1 và G3-2.

**Mục tiêu.** Chứng minh ba lớp phòng vệ của webhook hoạt động đúng. Đây là bằng chứng kỹ thuật quan trọng nhất mang ra buổi bảo vệ.

**Phạm vi file (sở hữu độc quyền).** `backend/test/webhook/**`

**Danh sách ca bắt buộc.** Lấy nguyên từ Tầng 2 Mục 13 của đặc tả:

- Webhook gửi trùng **ba lần** → chỉ ghi nhận **một** thanh toán
- Webhook sai chữ ký → bị từ chối, **không thay đổi dữ liệu**
- Webhook có dấu thời gian quá cũ → bị coi là phát lại và từ chối
- Webhook báo số tiền khác dự kiến → ghi nhận **đúng số thực nhận**, số dư phản ánh phần còn lại

**Ca bổ sung do gói này tự đề xuất:**

- Webhook chuyển **thừa** tiền → số dư đảo chiều đúng, không có xử lý ngoại lệ nào
- Hai webhook cùng khóa chống trùng về **đồng thời** → chỉ một cái được xử lý (kiểm cơ chế ràng buộc duy nhất ở cơ sở dữ liệu, không phải kiểm-rồi-ghi)
- Webhook hợp lệ → khoản chi `ACTIVE` của nhóm chuyển sang `LOCKED`, giống hệt đường thủ công
- Chữ ký tính trên phần thân đã bị sửa một ký tự → bị từ chối
- Log của webhook **không chứa** chữ ký

**Xong khi.**

- [ ] Toàn bộ ca trên xanh trên CI
- [ ] Mỗi ca có chú thích ghi rõ nó kiểm quy tắc QT-xx nào
- [ ] Có một script chạy được bằng tay để **demo trực tiếp ba trường hợp phòng vệ** trong buổi bảo vệ, không phải chạy bộ test

---

## Cổng nghiệm thu Đợt 3

- [ ] Toàn bộ kiểm thử Tầng 1 và Tầng 2 của cả ba đợt **xanh trên CI**
- [ ] Ứng dụng chạy được trên **thiết bị Android thật**
- [ ] **Kịch bản demo số 3 chạy được:** thanh toán qua webhook thành công, và thanh toán chuyển thiếu tiền
- [ ] **Kịch bản demo số 4 chạy được:** webhook sai chữ ký bị từ chối, webhook lặp lại không ghi trùng, webhook cũ bị coi là phát lại
- [ ] **Phần quét mã QR của kịch bản demo số 6 chạy được đầu-cuối:** yêu cầu thanh toán tạo ở Đợt 1 (đường thủ công đã xác nhận ở cổng Đợt 1) nay quét được mã VietQR, webhook về, số dư cập nhật đúng — hoàn tất phần còn thiếu của kịch bản 6
- [ ] **Kịch bản demo số 7 chạy được trên thiết bị thật:** bật chế độ máy bay, tạo hai khoản chi, tắt chế độ máy bay, hai khoản chi tự đồng bộ lên máy chủ
- [ ] Kịch bản demo số 2 chạy được (nếu G3-5 không bị cắt)
- [ ] Tắt worker, tạo vài khoản chi, bật worker lại → thông báo vẫn tới, không mất job
- [ ] Ba tình huống xung đột ngoại tuyến đều xử lý được và hiển thị thông điệp dễ hiểu
- [ ] Tổng số dư mọi nhóm vẫn bằng 0 sau khi chạy hết các kịch bản trên
