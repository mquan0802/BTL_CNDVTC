# Thiết kế: Cổng thông báo

**Ngày:** 2026-10-23 · **Trạng thái:** chờ duyệt trước khi viết kế hoạch triển khai
**Thực hiện:** gói G3-3 (`notifications` + worker) trong [Đợt 3](../plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md)
**Chi tiết hoá:** [spec hệ thống](2026-09-01-quan-ly-chi-tieu-nhom-design.md) Mục 7.7 (thông báo), Mục 7.10 (màn quản trị), Mục 8 (kiến trúc) — *chưa áp dụng, chờ duyệt*

> Cổng thông báo **chạy trong chính tiến trình API**, không tách service. Hệ quả trực tiếp:
> mọi lỗi của nó đều có cửa giết cả API nếu không bọc. Toàn bộ Mục 7 của tài liệu này tồn
> tại vì lý do đó, và nó là mục quan trọng nhất ở đây — không phải lược đồ bảng.
>
> **Bản sửa 2026-10-24.** Vẽ lại năm luồng dạng sơ đồ tuần tự để soát (nay là [Phụ lục A](#phụ-lục-a--sơ-đồ-tuần-tự-kiểm-chứng))
> và phát hiện bốn lỗ hổng, trong đó một lỗ hổng nặng: `runOnTransactionCommit` ném lỗi khi gọi
> ngoài `@Transactional()`, mà `friendships.service.ts` không có transaction nào — bản đầu của
> tài liệu sẽ dẫn tới việc cổng thông báo giết chính API kết bạn. Vá bằng **QĐ-14**. Ba lỗ hổng
> còn lại vá ở Mục 7.1, Mục 9.2 và Mục 12.

---

## 1. Bối cảnh

Spec hệ thống hứa thông báo đẩy ở Mục 7.7 và vẽ một `Notification Worker` riêng ở Mục 8,
nhưng chưa có gì chạy. Thứ đang tồn tại trong mã nguồn:

| Chỗ | Trạng thái hôm nay |
|---|---|
| [`FriendNotificationDispatcher`](../../../backend/src/modules/friendships/interfaces/friend-notification-dispatcher.interface.ts) | Interface có, cài đặt là `Noop` chỉ ghi log |
| [`friendships.service.ts:50`](../../../backend/src/modules/friendships/friendships.service.ts#L50) | `await dispatcher.notify(...)` — chờ xong mới trả về client |
| [`expenses.controller.ts:67`](../../../backend/src/modules/expenses/expenses.controller.ts#L67) | Swagger đã mô tả *"Đẩy notification bất đồng bộ sau transaction"*, chưa có gì phía sau |
| Màn quản trị (Mục 7.10) | Khối **"Đẩy thông báo"** hiện nhãn "đang phát triển" |
| Mobile | Có `firebase_core` + `firebase_auth`, **chưa** có `firebase_messaging` |

Hai thứ repo đã có mà thiết kế này dùng lại nguyên vẹn, không dựng mới:

- **Khuôn "chạy sau commit"** — [`LedgerService.appendAfterCommit`](../../../backend/src/modules/ledger/ledger.service.ts#L60-L67)
  đã bọc `runOnTransactionCommit` của `typeorm-transactional` trong `try/catch` và chạy ngay khi
  không có transaction. Đây đúng là thứ QĐ-14 cần, và đã được test tích hợp chứng minh chạy được
  ([`expense-idempotency.integration.spec.ts:84`](../../../backend/src/modules/expenses/expense-idempotency.integration.spec.ts#L84)).
  `NotificationsService.notifyAfterCommit` **bắt chước khuôn này**, không phát minh cơ chế mới.
- **Hình dạng bảng `share_channels`** ([entity](../../../backend/src/modules/admin/entities/share-channel.entity.ts)) —
  danh mục kênh do admin bật tắt, hành vi nằm trong dữ liệu. `notification_channels` bê
  gần như y nguyên để màn quản trị dùng lại được cùng một khuôn giao diện.

---

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| **QĐ-1** | Hàng đợi là **một bảng trong Postgres**, không dùng BullMQ/Redis | Bảng `notifications` vốn đã phải có cho hộp thư in-app, nên nó gánh luôn vai hàng đợi: không thêm hạ tầng, không thêm container phải nhớ bật lúc bảo vệ. Redis có trong `docker-compose` nhưng backend chưa có client nào — thêm nó là thêm một miền hỏng hóc thứ hai để đổi lấy thông lượng ứng dụng này không bao giờ chạm tới (Mục 4.1) |
| **QĐ-2** | Ghi dòng thông báo **sau khi transaction nghiệp vụ commit**, không ghi bên trong | Ghi bên trong thì một lỗi của thông báo sẽ **rollback cả nghiệp vụ** — khoản chi biến mất vì không gửi nổi một cái push. Đó đúng là thứ nguyên tắc "thông báo hỏng thì chỉ ghi log" cấm. Giá phải trả được nêu thẳng ở Mục 8.1 |
| **QĐ-3** | Gọi dispatcher **thẳng sau commit** (trễ ~0), cron 30s chỉ làm **lưới an toàn** | Chu kỳ cron là lựa chọn, không phải ràng buộc. Đẩy nó ra khỏi đường chạy chính thì độ trễ về ~0 mà vẫn giữ được tính bền khi tiến trình chết giữa chừng (Mục 4.2) |
| **QĐ-4** | Dispatcher là **vòng rút cạn** có cờ chống chồng lượt, không phải "mỗi tick một mẻ" | Nút thắt của broadcast là số dòng xử lý mỗi lượt, không phải khoảng cách giữa các lượt. Vòng rút cạn ngắn hơn cách chia mẻ theo tick chứ không dài hơn (Mục 4.3) |
| **QĐ-5** | Lỗi gửi chia **ba nhánh**: token chết → xoá token; lỗi của mình → `FAILED` + log ERROR; lỗi thoáng qua → retry tối đa 5 lần | Retry chỉ có nghĩa với lỗi thoáng qua. Retry một `invalid-argument` là biến bug ồn ào thành bug im lặng. Retry một token đã gỡ app là đốt lệnh gọi mạng vĩnh viễn — việc đúng ở đó là **dọn token** (Mục 5) |
| **QĐ-6** | Mỗi thông báo có **hạn dùng** (`expires_at`); quá hạn thì `EXPIRED`, không gửi | Chặn tình huống server sập hai ngày, sống lại bắn một tràng "B vừa xác nhận thanh toán" từ thứ Ba tuần trước. Retry không thay được van này (Mục 5.3) |
| **QĐ-7** | Ngưỡng bỏ cuộc **cố ý để thấp** (5 lần, ~45 phút) | Hộp thư in-app đổi bản chất của thất bại: hết lượt thử thì người dùng **không mất thông tin**, mở app vẫn thấy đủ. Thứ mất chỉ là tiếng "ting". Cố thêm 20 lần để giành lại một tiếng "ting" đã cũ 40 phút là không đáng |
| **QĐ-8** | **Hộp thư in-app không phải một kênh** và không tắt được; cấu hình bật/tắt chỉ áp cho các kênh gửi ra ngoài | Nếu coi in-app là kênh thì mỗi thông báo sinh thêm một dòng delivery vô dụng. "Tắt thông báo" nghĩa là **tắt làm phiền**, không phải xoá thông tin — tắt thông báo hệ thống thì không kêu nữa nhưng mở app vẫn đọc được |
| **QĐ-9** | **Loại thông báo là hằng trong mã**, không phải bảng; **kênh** thì là bảng | Một loại thông báo chỉ tồn tại khi có chỗ trong mã phát ra nó — bảng loại sẽ chứa toàn dòng chết hoặc dòng không ai bắn. Kênh thì ngược lại: admin bật tắt và sắp xếp được mà không cần phát hành lại app, đúng như `share_channels` đã làm |
| **QĐ-10** | Admin thêm được dòng kênh mới, nhưng **key không có adapter trong mã thì bị từ chối ngay lúc tạo** | Không hứa suông. Bảng kênh mở đường cho EMAIL/SMS sau này, nhưng không giả vờ rằng thêm một dòng là có một cổng chạy được |
| **QĐ-11** | Thiếu credential Firebase thì **kênh PUSH tự tắt và ghi WARN**, API vẫn khởi động bình thường | Trái với quy ước "thiếu biến môi trường thì không cho chạy" ở [`env.validation.ts`](../../../backend/src/config/env.validation.ts), và cố ý trái: dựng môi trường dev hoặc chạy test không nên cần tài khoản Firebase. Thông báo không được phép là điều kiện để API sống |
| **QĐ-12** | Đợt này **chỉ có kênh PUSH**, chỉ nhắm Android | Email cần SMTP, iOS cần APNs key và tài khoản Apple Developer. Cả hai nằm ngoài đường đi tới bản demo, và bảng kênh đã để sẵn chỗ |
| **QĐ-13** | Trước mỗi lần gửi (cả lần đầu và mỗi lần retry), nếu `notifications.read_at` đã có giá trị thì **bỏ gửi**, đánh `SKIPPED`, không tính là lỗi | Dòng hộp thư hiện ngay lúc xếp hàng (QĐ-2), độc lập với việc push có gửi được hay không. Người dùng có thể tự mở app và đọc trong lúc push đang nằm chờ retry (tới ~45 phút theo QĐ-7). Không chặn thì lần retry cuối vẫn bắn một cú "ting" cho việc người dùng đã biết và đã xử lý từ trước — đúng kiểu làm phiền vô ích mà việc cho tắt được thông báo (QĐ-8) đã nhằm tránh (Mục 5.5) |
| **QĐ-14** | Mọi điểm gọi dùng **một hàm bọc `notifyAfterCommit()`**, không gọi thẳng `runOnTransactionCommit` | `runOnTransactionCommit` **ném lỗi đồng bộ** khi gọi ngoài `@Transactional()`: `Error('No hook manager found in context')`. Lỗi đó xảy ra *trước* khi promise được tạo nên **thoát ra ngoài `.catch()`** và giết luôn request nghiệp vụ — đúng thứ cả thiết kế này sinh ra để chặn. Mà không phải service nào cũng có transaction: [`friendships.service.ts`](../../../backend/src/modules/friendships/friendships.service.ts) chỉ `save()` một dòng, không có decorator nào. Hàm bọc làm hai ca giống hệt nhau nên không ai phải nhớ hàm nào có transaction (Mục 7.1) |
| **QĐ-15** | **Không giữ transaction nào qua lời gọi mạng.** Nhận việc bằng **một câu `UPDATE ... RETURNING`** tự commit, rồi mới gọi FCM | `FOR UPDATE` giữ khoá tới hết transaction. Viết kiểu `BEGIN → SELECT FOR UPDATE → gọi FCM → UPDATE → COMMIT` là giữ **một connection trong pool 10** và khoá 500 dòng suốt 10–30 giây chờ Google. Câu `UPDATE ... RETURNING` vừa lấy việc vừa đẩy `next_attempt_at` tới mốc backoff kế tiếp, nên nhả khoá rồi vẫn không ai lấy lại được, và tiến trình chết giữa chừng thì tự được thử lại ở mốc đó — **không cần trạng thái `SENDING`, không cần job dọn dẹp** (Mục 4.3) |
| **QĐ-16** | Mọi thao tác chạm nhiều dòng đều **gom một câu lệnh**, chia mẻ 1.000. Cấm `repo.save(mảng)`, cấm vòng lặp gọi DB | Đây không phải tối ưu sớm mà là cách viết đúng ở mọi quy mô — có thêm Redis cũng không cứu được một vòng lặp 500 lượt đi về. `repo.save(mảng)` của TypeORM chạy **một câu INSERT cho mỗi phần tử** vì nó phải tự đoán thêm mới hay cập nhật; `repo.insert(mảng)` mới sinh một câu nhiều `VALUES`. Bẫy này im lặng: chạy vẫn đúng, chỉ chậm gấp vài trăm lần, và với vài chục người lúc dev thì không ai thấy. Mẻ **1.000** là con số chọn cho thoải mái bộ nhớ và độ dài câu lệnh, không phải con số bị ép (xem Mục 4.5 về trần cứng thật) |

---

## 3. Sơ đồ tổng thể

Nét liền là đường chạy chính, **nét đứt** là nhánh lỗi và lưới an toàn.

```mermaid
flowchart TB
    subgraph BIZ["① LUỒNG NGHIỆP VỤ — không bao giờ chờ thông báo"]
        direction LR
        B1["POST /groups/:id/expenses<br/>@Transactional()"]
        B2["ghi EXPENSE + SHARES + LEDGER"]
        B3["COMMIT"]
        B4["201 trả về client"]
        B1 --> B2 --> B3 --> B4
    end

    B3 -.->|runOnTransactionCommit| ENQ

    subgraph ENQ["② XẾP HÀNG — ngoài transaction, không await"]
        E1["INSERT notifications<br/>1 dòng / người nhận"]
        E2["đọc notification_preferences<br/>lọc theo kênh đang bật"]
        E3["INSERT notification_deliveries<br/>status = PENDING"]
        E1 --> E2 --> E3
    end

    E3 -->|"void drain().catch(log)"| DRAIN
    CRON["⏱ cron 30s<br/>lưới an toàn"] -.->|drain| DRAIN

    subgraph DRAIN["③ VÒNG RÚT CẠN — cờ isDraining chặn chồng lượt"]
        D1["SELECT ... PENDING<br/>LIMIT 500 FOR UPDATE SKIP LOCKED"]
        D2{"hết hạn?"}
        D3["EXPIRED"]
        D2b{"đã đọc rồi?"}
        D3b["SKIPPED<br/>(QĐ-13)"]
        D4["gom device_tokens<br/>→ adapter PUSH"]
        D1 --> D2
        D2 -->|có| D3
        D2 -->|không| D2b
        D2b -->|có| D3b
        D2b -->|không| D4
        D4 --> D1
    end

    D4 --> FCM(("☁ FCM<br/>sendEach<br/>500 tin / lệnh"))
    FCM --> CLS{"phân loại lỗi"}
    CLS -->|thành công| OK["SENT"]
    CLS -.->|token chết| DEL["xoá device_token<br/>+ FAILED"]
    CLS -.->|lỗi của mình| ERR["FAILED + log ERROR"]
    CLS -.->|thoáng qua| RETRY["attempts++<br/>next_attempt_at += backoff<br/>&gt; 5 lần → FAILED"]
    RETRY -.-> CRON

    OK --> APP(["📱 push trên máy"])
    DEL -.-> INBOX(["📥 hộp thư in-app<br/>luôn thấy, bất kể push"])
    ERR -.-> INBOX
    E1 --> INBOX
```

Đọc một ý quan trọng từ hình: **hộp thư in-app nhận dữ liệu ở bước ②**, trước và độc lập với
mọi thứ có thể hỏng ở bước ③. Đó là lý do ngưỡng retry ở QĐ-7 được để thấp.

Năm luồng cụ thể — đường chạy chính, retry, tạo khi mất mạng, rollback, broadcast — vẽ dạng
sơ đồ tuần tự ở **[Phụ lục A](#phụ-lục-a--sơ-đồ-tuần-tự-kiểm-chứng)**.

---

## 4. Luồng phát

### 4.1 Vì sao hàng đợi là một bảng

Ba phương án đã cân:

| | Bảng + cron | Bắn thẳng, không lưu | BullMQ + Redis |
|---|---|---|---|
| Dep mới | `@nestjs/schedule` | 0 | `bullmq` + `ioredis` |
| Hạ tầng phải sống | chỉ Postgres | không | **+ Redis** |
| Mất job khi restart | không | **mất** | không |
| Retry/backoff | tự viết (~20 dòng) | không có | đóng hộp |
| Lên lịch (nhắc nợ, chi tiêu định kỳ Mục 7.6) | cron dùng ké, free | không có | repeatable jobs |
| Test | gọi thẳng `tick()` | khó quan sát | cần Redis hoặc mock |

Phương án "bắn thẳng" bị loại vì một lý do cụ thể chứ không vì thiếu tính năng: handler async
ném lỗi ngoài `try/catch` trong Node là `unhandledRejection` — đúng kiểu chết cả tiến trình mà
cả thiết kế này sinh ra để tránh. BullMQ bị hoãn chứ không bị loại: xem Mục 10.

### 4.2 Xếp hàng sau commit

```ts
// trong service đang có @Transactional()
runOnTransactionCommit(() => {
  void this.notifications
    .enqueue({ type: 'EXPENSE_CREATED', recipientIds, title, body, data })
    .catch((err) => this.logger.error('Xếp hàng thông báo thất bại', err));
});
```

Ba tính chất bắt buộc nằm hết trong đoạn trên:

1. **Chạy sau commit** — `runOnTransactionCommit` chỉ gọi lại khi transaction đã commit thật.
   Transaction rollback thì callback không bao giờ chạy, nên không có chuyện thông báo về một
   khoản chi đã biến mất.
2. **Không `await`** — client nhận `201` ngay, không chờ một truy vấn nào của thông báo.
3. **`.catch`** — `enqueue` ném lỗi thì ghi log rồi thôi. Không có `throw` nào thoát ra được.

`enqueue` làm đúng **hai câu lệnh**, cả hai là truy vấn local, không có I/O mạng:

```sql
-- ① hộp thư: một dòng mỗi người nhận, một câu nhiều VALUES, mẻ 1.000 (QĐ-16)
INSERT INTO notifications (user_id, type, title, body, data, expires_at)
VALUES (...), (...), ... RETURNING id, user_id, type;

-- ② delivery: lọc preference ngay trong câu ghi, không kéo dữ liệu về app
INSERT INTO notification_deliveries (notification_id, channel_key, status, next_attempt_at)
SELECT n.id, c.key, 'PENDING', now()
FROM notifications n
CROSS JOIN notification_channels c
LEFT JOIN notification_preferences p
  ON p.user_id = n.user_id AND p.channel_key = c.key AND p.type = n.type
WHERE n.id = ANY($1)
  AND c.enabled
  AND (COALESCE(p.enabled, true) OR n.type = 'DEBT_REMINDER');
```

Câu ② gộp luôn việc đọc `notification_preferences` vào việc ghi: Postgres tự lọc, dữ liệu
không rời khỏi máy chủ CSDL. `COALESCE(p.enabled, true)` là chỗ hiện thực quy tắc **"không có
dòng nghĩa là dùng mặc định"** (Mục 6.3), và vế `OR n.type = 'DEBT_REMINDER'` là lớp chặn thứ
hai cho loại bắt buộc (Mục 9.1).

Người đã tắt kênh thì **không sinh dòng delivery** — không có dòng rác để sau này phải lọc
trong mọi truy vấn.

### 4.3 Vòng rút cạn

Mỗi mẻ 500 dòng tốn **ba tới bốn câu lệnh**, không phải 500 (QĐ-16). Và không câu nào mở
transaction bao quanh lời gọi FCM (QĐ-15).

```
drain():
  nếu isDraining → thoát ngay
  isDraining = true
  try:
    lặp:
      rows = NHẬN VIỆC   ← một câu UPDATE ... RETURNING, tự commit (xem dưới)
      nếu rỗng → dừng
      tách những dòng quá expires_at → EXPIRED
      tách những dòng đã đọc (notification.read_at IS NOT NULL) → SKIPPED   // QĐ-13
      ──────── từ đây KHÔNG còn giữ connection nào ────────
      gom phần còn lại theo channel_key → adapter.send(batch)   // 1 lệnh FCM / 500 token
      ghi kết quả theo MẺ:
        UPDATE ... SET status='SENT'   WHERE id = ANY(thành công)
        UPDATE ... SET status='FAILED' FROM (VALUES ...) -- mỗi dòng một mã lỗi
        DELETE FROM device_tokens      WHERE token = ANY(token chết)
        -- lỗi thoáng qua: KHÔNG ghi gì, mốc thử lại đã đặt sẵn lúc nhận việc
  catch err:
    logger.error(...)     // KHÔNG throw lên trên
  finally:
    isDraining = false    // kể cả khi ném lỗi, nếu không thì cổng chết vĩnh viễn
```

**Câu nhận việc** (QĐ-15) — vừa lấy ra vừa đánh dấu, trong một câu tự commit:

```sql
WITH claimed AS (
  UPDATE notification_deliveries d
  SET attempts = d.attempts + 1,
      next_attempt_at = now() + make_interval(secs => COALESCE(($1::int[])[d.attempts + 1], 1800))
  WHERE d.id IN (
    SELECT id FROM notification_deliveries
    WHERE status = 'PENDING' AND next_attempt_at <= now()
      AND channel_key IN (SELECT key FROM notification_channels WHERE enabled)
    ORDER BY next_attempt_at
    LIMIT $2
    FOR UPDATE SKIP LOCKED
  )
  RETURNING d.id, d.notification_id, d.channel_key, d.attempts
)
SELECT c.*, n.user_id, n.type, n.title, n.body, n.data, n.expires_at, n.read_at
FROM claimed c JOIN notifications n ON n.id = c.notification_id;
```

`$1` là mảng độ trễ (giây) **sau** lần thử thứ n — `[30, 120, 600, 1800, 1800]` — nên Postgres
đọc `$1[attempts_cũ + 1]`. Mảng chỉ được định nghĩa một lần trong mã TypeScript và truyền vào,
không lặp lại trong SQL, để bảng backoff ở Mục 5.2 và câu lệnh này không thể lệch nhau. `JOIN
notifications` nằm ngay trong câu nhận việc nên đọc nội dung thông báo không tốn thêm một câu
lệnh, và mệnh đề `IN (... WHERE enabled)` là chỗ hiện thực việc "admin tắt cổng thì ngừng gửi".

`COALESCE(..., 1800)` không phải trang trí. Dòng đã được nhận 5 lần mà tiến trình chết trước khi ghi
được kết quả vẫn là `PENDING`, nên sẽ được nhận **lần thứ 6** — mà mảng chỉ có 5 phần tử, `[6]` là `NULL`,
và `next_attempt_at` là `NOT NULL`. Thiếu `COALESCE` thì câu nhận việc hỏng với **mọi** lượt từ đó, tức
cổng ngừng gửi cho cả hệ thống chỉ vì một dòng kẹt. Dòng có `attempts > 5` được đánh `FAILED
MAX_ATTEMPTS` mà không gọi adapter.

Hệ quả cho cờ `isDraining`: vì câu nhận việc đã nguyên tử, hai vòng chạy chồng nhau **không thể** lấy
trùng một dòng. Cờ giữ lại vì rẻ — để hai vòng khỏi cùng gõ cửa DB — nhưng chống gửi trùng là việc của
câu lệnh này, không phải của cờ.

Ba thứ câu này làm cùng lúc:

- **Lấy việc.** `FOR UPDATE SKIP LOCKED` khiến hai tiến trình chạy song song không bao giờ lấy
  trúng cùng một dòng — người sau bỏ qua dòng đã khoá và lấy mẻ kế tiếp thay vì đứng chờ.
- **Đánh dấu đã nhận.** Đẩy `next_attempt_at` tới tương lai. Đây là mấu chốt: chỉ `SELECT` rồi
  commit là nhả khoá mà **không để lại dấu vết** — dòng vẫn `PENDING`, vẫn tới hạn, nên lượt
  sau hoặc instance khác lại lấy đúng chúng và gửi trùng.
- **Nhả connection.** Một câu lệnh đơn lẻ tự nằm trong transaction của chính nó và tự commit,
  nên khoá chỉ sống vài mili-giây. Connection về pool **trước khi** chạm tới FCM.

Tiến trình chết sau khi nhận việc nhưng chưa gửi xong thì dòng vẫn `PENDING` với mốc backoff
kế tiếp — **tự được thử lại, không cần trạng thái `SENDING`, không cần job dọn dòng kẹt**. Giá
duy nhất: lần bị crash vẫn tiêu một lượt trong năm lượt.

Cờ `isDraining` chặn cron và lời gọi trực tiếp giẫm chân nhau **trong một tiến trình**;
`SKIP LOCKED` lo phần giữa nhiều tiến trình. `finally` không phải chi tiết làm cho đẹp: quên
nó thì một lỗi duy nhất làm cờ kẹt ở `true` và cổng ngừng gửi mãi mãi mà không có dấu hiệu gì.

### 4.4 Chi phí thật của broadcast

Broadcast **không nạp "toàn bộ người dùng" vô điều kiện**: dòng `notifications` (hộp thư) được
tạo cho mọi người vì in-app không tắt được (QĐ-8), nhưng dòng `notification_deliveries` (cú
push) chỉ được tạo cho người đang bật `SYSTEM_ANNOUNCEMENT` trên kênh `PUSH` — đúng luật lọc
chung ở Mục 4.2, không có nhánh riêng cho broadcast. Người tắt thông báo hệ thống thì không
tốn một lệnh gọi FCM nào, chỉ có một dòng hộp thư chờ họ mở app.

Với số dòng cần xử lý mỗi lượt, con số quyết định là số dòng đó, không phải chu kỳ cron. Vòng
rút cạn làm phần đó biến mất: nó chạy liên tục tới khi hết dòng.

Phía FCM, `sendEach` của `firebase-admin` nhận **500 tin mỗi lệnh** (mỗi tin một token, nội dung riêng — `sendEachForMulticast` chỉ gửi *cùng một nội dung*, không dùng được cho mẻ gồm nhiều loại thông báo), nên 5.000
người không phải 5.000 lệnh gọi mạng mà là **10**. Chi phí thật nằm ở `INSERT` 5.000 dòng hộp
thư — một câu `INSERT` nhiều `VALUES`, chia mẻ 1.000, dưới một giây.

Nói thẳng phần ước lượng: ứng dụng này có vài chục người dùng thật. Vòng rút cạn được chọn vì
nó **ngắn hơn** cách chia mẻ theo tick, không phải vì cần chịu tải. Ngưỡng cụ thể mà con số này
không còn đúng nữa — và cách chữa khi đó — nằm ở Mục 10.

Có một lối tắt native đã cân và không chọn: FCM topic (`/topics/system`) để Google tự fan-out,
một lệnh gọi cho vô số người. Không chọn vì trạng thái subscribe khi đó nằm ở Google chứ không
ở cơ sở dữ liệu của mình — công tắc trong app và thực tế nhận push có thể lệch nhau âm thầm,
và vẫn phải `INSERT` đủ dòng hộp thư nên chỉ tiết kiệm được 10 lệnh gọi. Giữ **một** đường gửi
duy nhất đáng giá hơn.

### 4.5 Mẻ 1.000 — trần cứng ở đâu và không ở đâu

**Trần cứng: 65.535 tham số một câu lệnh** — ghi trong
[Appendix K · PostgreSQL Limits](https://www.postgresql.org/docs/current/limits.html), dòng
*query parameters*. Đây là giới hạn của giao thức, không phải tuỳ chọn cấu hình nào sửa được:
trường đếm tham số trong thông điệp `Bind` khai là `Int16`
([Message Formats](https://www.postgresql.org/docs/current/protocol-message-formats.html)),
tức đúng hai byte — kiểm được ngay trong driver repo đang cài:

```js
// node_modules/pg-protocol/dist/serializer.js — bind()
writer.addInt16(len);   // len = số tham số

// node_modules/pg-protocol/dist/buffer-writer.js
addInt16(num) {
  this.buffer[this.offset++] = (num >>> 8) & 0xff;   // 2 byte → tối đa 65.535
  this.buffer[this.offset++] = (num >>> 0) & 0xff;
}
```

Đáng sợ ở chỗ `& 0xff` **cắt im lặng**: truyền 70.000 tham số thì client ghi `70000 & 0xffff =
4464` vào ô đếm rồi vẫn gửi đủ 70.000 giá trị, server nhận thông điệp lệch và trả một lỗi giao
thức khó đoán — không phải một lỗi "quá nhiều tham số" tử tế.

> **Nếu gặp con số 32.767 ở đâu đó thì đừng hoang mang.** Máy chủ đọc hai byte ấy dạng
> *unsigned* nên trần thật là 65.535, nhưng một số driver từng đọc thành *signed short* và tự
> chặn ở 32.767 — pgjdbc [mới sửa ở bản 42.4.0](https://github.com/pgjdbc/pgjdbc/pull/2525),
> [asyncpg tới nay vẫn chặn](https://github.com/MagicStack/asyncpg/issues/1390). Với `pg` của
> Node thì là 65.535, vì nó ghi unsigned như đoạn mã trên.

**Trần này KHÔNG áp cho mọi câu trong thiết kế.** Chỉ câu nào truyền giá trị từ ứng dụng xuống
mới tính tham số:

| Câu | Có tham số theo dòng? | Trần 65.535 áp? |
|---|---|---|
| `INSERT INTO notifications ... VALUES (...), (...)` | có, ~7 mỗi dòng | **có** |
| `INSERT ... SELECT` (deliveries, broadcast) | không — Postgres tự đọc tự ghi | không |
| `UPDATE ... WHERE id = ANY($1)` | một tham số mảng duy nhất | không |
| Câu nhận việc `UPDATE ... RETURNING` | không | không |

**Nên 1.000 không phải con số bị ép.** Với 7 cột thì trần thật nằm quanh 9.000 dòng. Chọn 1.000
là để thoải mái bộ nhớ khi dựng mảng và giữ mỗi câu lệnh ngắn; với các câu set-based thì chia
mẻ là để **một mẻ hỏng không kéo cả đợt** (Mục 9.2), chẳng liên quan gì tới tham số.

---

## 5. Xử lý lỗi gửi

### 5.1 Ba nhánh

Retry chỉ có nghĩa với lỗi thoáng qua. FCM trả mã lỗi phân biệt được, nên mỗi nhánh một hành
động khác hẳn:

| Nhánh | Mã FCM điển hình | Hành động | Vì sao không retry |
|---|---|---|---|
| **Token chết** | `messaging/registration-token-not-registered`, `messaging/invalid-registration-token` | **Xoá dòng khỏi `device_tokens`**, delivery → `FAILED` | Máy đã gỡ app hoặc token đã xoay vòng. Gửi lại một triệu lần vẫn thế. Đây không phải "không retry" mà là **tự chữa**: mỗi lần gặp là bảng token sạch thêm một dòng |
| **Lỗi của mình** | `messaging/invalid-argument`, `messaging/invalid-payload`, `messaging/payload-size-limit-exceeded`, `messaging/authentication-error`, `messaging/mismatched-credential`, `messaging/invalid-apns-credentials` | `FAILED` ngay, **log mức ERROR** kèm mã lỗi và id | Payload sai hoặc credential sai là bug trong mã/cấu hình. Retry biến một bug ồn ào thành một bug im lặng |
| **Thoáng qua** | `messaging/server-unavailable` (503), `messaging/internal-error` (500), `messaging/message-rate-exceeded`, `messaging/device-message-rate-exceeded`, và lỗi mạng không mang mã FCM (timeout, DNS, `ECONNRESET`) | `attempts++`, đặt `next_attempt_at`, tối đa **5 lần** | Chỉ nhánh này mới có cơ hội khác đi ở lần sau |

Toàn bộ phần này là một hàm thuần `classifyPushError(code: string | undefined): 'DEAD_TOKEN' | 'PERMANENT' | 'TRANSIENT'`
— không chạm DB, không chạm mạng, test được bằng bảng tham số. Chuỗi mã lấy từ bảng
[FCM Error Codes](https://firebase.google.com/docs/cloud-messaging/error-codes) của Firebase,
**không** từ trí nhớ: bản nháp đầu của tài liệu này ghi `sender-id-mismatch` và
`quota-exceeded`, cả hai đều **không tồn tại** ở Admin SDK.

Hai quy tắc ở các rìa:

- **Không có mã** (`code === undefined`) → `TRANSIENT`. Đó là lỗi mạng thô (`ECONNRESET`,
  timeout, DNS) vốn không mang mã FCM, và chúng đúng là loại nên thử lại.
- **Có mã nhưng không nằm trong bảng trên** → `PERMANENT`, không phải `TRANSIENT`. Hỏng ồn ào
  hơn hỏng im lặng: một mã mới mà ta chưa biết thì nên hiện ra trong log ngay lần đầu, chứ không
  nên âm thầm thử lại năm lần rồi biến mất.

`messaging/mismatched-credential` nằm ở **lỗi của mình**, không phải token chết: nó nghĩa là
credential Firebase của ta không nhắn được token này (khác dự án). Xoá token vì mã này là xoá
nhầm token hoàn toàn tốt chỉ vì cấu hình sai — và sẽ xoá sạch bảng `device_tokens` trong một
lượt gửi.

### 5.2 Backoff

| Lần | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Chờ trước khi thử | ngay | 30 giây | 2 phút | 10 phút | 30 phút |

Hết lần 5 → `FAILED`, dừng hẳn. Không có retry vô hạn ở bất kỳ nhánh nào.

Mốc kế tiếp được đặt **lúc nhận việc**, không phải lúc biết kết quả (QĐ-15). Hệ quả gọn: lỗi
thoáng qua **không cần ghi gì** ở các lần 1–4 — dòng vẫn `PENDING` với mốc đã đặt sẵn, tự tới
lượt. Riêng **lần thứ 5** thì phải ghi `FAILED`, vì không còn lần 6 để mốc kế tiếp trỏ tới; bỏ
sót ca này là để dòng `PENDING` mãi và bị nhận việc lại vô hạn. Nên ba nhóm cần một câu `UPDATE`:
thành công, hỏng vĩnh viễn, và thoáng qua ở lần cuối.

### 5.3 Hạn dùng

`expires_at` tính lúc xếp hàng, theo loại:

| Loại | Hạn |
|---|---|
| `DEBT_REMINDER` | 24 giờ |
| `SYSTEM_ANNOUNCEMENT` | 7 ngày |
| Còn lại | 1 giờ |

Quá hạn thì delivery thành `EXPIRED`, không gửi, không tính là lỗi. "Quá hạn" và TTL khai cho FCM đều tính bằng `now()` **của Postgres** trong câu nhận việc, không bằng đồng hồ server ứng dụng — hai máy lệch đồng hồ (đo được Neon nhanh hơn máy dev 2,2 giây) thì so chéo là gửi tin đã hết hạn. Dòng `notifications` **vẫn
nằm nguyên trong hộp thư** — hết hạn là hết hạn với cái push, không phải với thông tin.

Cùng giá trị đó khai vào `android.ttl` của gói tin FCM để Google tự bỏ nếu máy offline quá lâu
— tính năng có sẵn, không phải viết.

### 5.4 Một người nhiều máy

Một dòng delivery ứng với một người, mà một người có thể có nhiều token. Quy tắc gộp kết quả:

- Ít nhất một token thành công → `SENT`.
- Tất cả thất bại, có ít nhất một lỗi thoáng qua → retry (chỉ gửi lại cho những token chưa thành công).
- Tất cả thất bại và đều là lỗi vĩnh viễn → `FAILED`.
- Người đó **không có token nào** → `FAILED`, `last_error = 'NO_TOKEN'`, không retry. Chưa cài
  app thì chờ cũng không có gì tới; hộp thư vẫn giữ đủ nội dung cho lần đăng nhập sau.

### 5.5 Đã đọc rồi thì khỏi bắn (QĐ-13)

Dòng `notifications` hiện trong hộp thư **ngay lúc xếp hàng** (QĐ-2), không chờ push gửi được.
Giữa lúc đó và lần retry cuối (tới ~45 phút theo QĐ-7), người dùng có thể đã tự mở app và đọc.

Vòng rút cạn kiểm `read_at` **ngay trước mỗi lần gửi**, kể cả lần đầu — không chỉ ở lần retry:

```
trước khi gọi adapter.send(batch):
  tách những delivery mà notification.read_at IS NOT NULL → status = SKIPPED
  chỉ gửi phần còn lại
```

`SKIPPED` không phải lỗi, không ghi `last_error`, không retry. Khác `EXPIRED` (QĐ-6) ở nguyên
nhân: `EXPIRED` là "để muộn quá không còn ý nghĩa", `SKIPPED` là "người nhận đã tự biết rồi".

Việc kiểm diễn ra lúc gửi, không phải lúc đọc — đọc một thông báo không cần huỷ delivery đang
chờ trong hàng đợi, vòng rút cạn tự bỏ qua nó ở lượt kế tiếp.

`read_at` chỉ được đặt khi người dùng **chủ động bấm** (Mục 12), không phải khi họ mở màn hộp
thư. Nên QĐ-13 chặn ít ca hơn vẻ ngoài của nó: chỉ chặn khi người dùng đã thật sự xử lý. Người
lướt qua danh sách rồi thoát vẫn nhận push muộn — và như vậy là đúng, vì với họ việc đó vẫn
chưa được xử lý.

---

## 6. Mô hình dữ liệu

Bốn bảng. Mỗi bảng một việc; ranh giới giữa chúng là ranh giới giữa "có chuyện gì xảy ra"
(`notifications`), "gửi ra sao" (`notification_deliveries`), "gửi bằng cổng nào"
(`notification_channels`), và "gửi tới máy nào" (`device_tokens`).

```mermaid
erDiagram
    USERS ||--o{ NOTIFICATIONS : "nhận"
    USERS ||--o{ DEVICE_TOKENS : "đăng ký"
    USERS ||--o{ NOTIFICATION_PREFERENCES : "cấu hình"
    NOTIFICATIONS ||--o{ NOTIFICATION_DELIVERIES : "phát qua"
    NOTIFICATION_CHANNELS ||--o{ NOTIFICATION_DELIVERIES : "bằng cổng"
    NOTIFICATION_CHANNELS ||--o{ NOTIFICATION_PREFERENCES : "bật/tắt theo cổng"
```

Theo quy ước đã chốt ở [`schema.md`](schema.md): khóa chính UUID `gen_random_uuid()`, mọi cột
thời gian là `timestamptz`.

### 6.1 `notification_channels` — cổng, do admin cấu hình

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `uuid` PK | |
| `key` | `varchar(30)` UNIQUE | `PUSH`, sau này `EMAIL`, `SMS`… Phải khớp một adapter trong mã (QĐ-10) |
| `label` | `varchar(100)` | Hiện trong màn cài đặt của người dùng |
| `enabled` | `boolean` default `true` | Admin tắt cổng → toàn hệ thống ngừng gửi qua cổng đó |
| `sort_order` | `int` default `0` | |
| `created_at` / `updated_at` | `timestamptz` | |

Seed: một dòng `PUSH`. Không có cột cấu hình JSON — adapter đọc credential từ biến môi trường,
không phải từ bảng, vì nhét secret vào bảng cho admin sửa là mở một lỗ không cần mở.

### 6.2 `device_tokens`

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` FK → `users` `ON DELETE CASCADE` | index |
| `token` | `text` UNIQUE | |
| `platform` | `varchar(10)` | `android` \| `ios` \| `web` |
| `created_at` / `last_seen_at` | `timestamptz` | |

`token` UNIQUE là một ràng buộc bảo mật, không phải chống trùng cho gọn. Một chiếc máy có thể
lần lượt đăng nhập bằng hai tài khoản; không có ràng buộc này thì thông báo của người cũ tiếp
tục nổ trên máy người mới. Đăng ký token dùng
`INSERT ... ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, last_seen_at = now()`
nên quyền sở hữu token luôn chuyển về người đăng nhập gần nhất. Đăng xuất thì xoá dòng.

### 6.3 `notification_preferences`

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `user_id` | `uuid` FK → `users` `ON DELETE CASCADE` | PK ghép |
| `channel_key` | `varchar(30)` FK → `notification_channels(key)` `ON DELETE CASCADE` | PK ghép |
| `type` | `varchar(40)` | PK ghép |
| `enabled` | `boolean` | |

**Không có dòng nghĩa là dùng mặc định của loại** (đang là: bật tất). Nhờ vậy người dùng mới
có đúng 0 dòng, và bảng chỉ lưu những chỗ họ thật sự đổi ý. Đây cũng là lý do không cần job
nào đi tạo dòng mặc định cho từng người khi admin thêm cổng mới.

### 6.4 `notifications` — sự kiện, đồng thời là hộp thư

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` FK → `users` `ON DELETE CASCADE` | người nhận; index `(user_id, created_at DESC)` |
| `type` | `varchar(40)` | hằng trong mã (QĐ-9) |
| `title` | `varchar(200)` | |
| `body` | `text` | |
| `data` | `jsonb` | tham số deep link: `groupId`, `settlementId`, `expenseId`…. Gói tin FCM mang thêm `notificationId` (id của chính dòng này) để app đánh dấu đúng dòng đã đọc khi người dùng bấm vào thông báo trên khay hệ thống |
| `expires_at` | `timestamptz` | QĐ-6 |
| `read_at` | `timestamptz` NULL | |
| `created_at` | `timestamptz(3)` | Làm tròn mili-giây **có chủ ý**: con trỏ phân trang đi qua `Date` của JS, còn `now()` có micro-giây — hai dòng cùng mili-giây sẽ bị bỏ sót giữa hai trang nếu cột không bị làm tròn |

Nội dung được **kết xuất sẵn thành chữ lúc xếp hàng**, không lưu khoá i18n rồi dựng lại lúc
đọc. Ứng dụng chỉ có tiếng Việt, và chữ chốt tại thời điểm sự kiện thì về sau đọc lại vẫn đúng
với lúc đó kể cả khi nhóm bị đổi tên.

### 6.5 `notification_deliveries` — một lần gửi qua một cổng

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `uuid` PK | |
| `notification_id` | `uuid` FK → `notifications` `ON DELETE CASCADE` | |
| `channel_key` | `varchar(30)` FK → `notification_channels(key)` | |
| `status` | `varchar(12)` | `PENDING` \| `SENT` \| `FAILED` \| `EXPIRED` \| `SKIPPED` (QĐ-13) |
| `attempts` | `int` default `0` | |
| `next_attempt_at` | `timestamptz` | |
| `last_error` | `text` NULL | mã lỗi FCM, để tra khi có người báo "không nhận được" |
| `sent_at` | `timestamptz` NULL | |

Ràng buộc `UNIQUE (notification_id, channel_key)` chặn việc xếp hàng hai lần cho cùng một cặp (và làm
câu `INSERT … SELECT` ở Mục 4.2 an toàn khi chạy lại nhờ `ON CONFLICT DO NOTHING`). Index duy nhất
mà vòng rút cạn cần:

```sql
CREATE INDEX idx_deliveries_pending ON notification_deliveries (next_attempt_at)
  WHERE status = 'PENDING';
```

Partial index: bảng sẽ gần như toàn dòng `SENT`, nên index chỉ cần phủ phần việc còn lại.

### 6.6 Danh mục loại thông báo (hằng trong mã)

| `type` | Sinh ra khi | Mặc định | Tắt được |
|---|---|---|---|
| `DEBT_REMINDER` | Chủ nợ bấm nhắc nợ (Mục 7.15) | bật | **không** |
| `SETTLEMENT_AWAITING_CONFIRMATION` | Có người báo đã chuyển tiền cho bạn | bật | có |
| `SETTLEMENT_CONFIRMED` | Bên nhận xác nhận đã nhận (báo bên trả). Nếu hoàn tất qua đối soát ngân hàng thì báo **cả bên nhận** ("Bạn đã nhận được tiền thanh toán"), vì bên nhận không tự bấm gì | bật | có |
| `SETTLEMENT_REJECTED` | Bên nhận từ chối | bật | có |
| `FRIEND_REQUEST` | Có lời mời kết bạn | bật | có |
| `GROUP_MEMBER_ADDED` | Bạn được thêm vào nhóm | bật | có |
| `EXPENSE_CREATED` | Có khoản chi mới liên quan tới bạn | bật | có |
| `EXPENSE_PAID_BY_YOU` | Có người ghi bạn là người đã trả tiền (Mục 7.4) | bật | có |
| `EXPENSE_UPDATED` | Người tạo sửa một khoản chi mà bạn có phần hoặc là người trả | bật | **có** |
| `RECURRING_EXPENSE_DUE` | Chi tiêu định kỳ tới hạn (Mục 7.6) | bật | có |
| `SYSTEM_ANNOUNCEMENT` | Admin đẩy thông báo hệ thống | bật | có |

`EXPENSE_UPDATED` tắt được **có chủ ý**: một người sửa khoản chi nhiều lần sẽ sinh nhiều thông báo liên
tiếp, và người nhận phải có quyền từ chối sự ồn đó. Loại bắt buộc chỉ dành cho thứ người nhận không có
quyền từ chối. Chưa có giới hạn tần suất cho loại này — nếu thực tế vẫn ồn thì thêm sau, tắt được đã là
van thoát. Mọi lần sửa đều thông báo, kể cả chỉ đổi mô tả hay ảnh hoá đơn.

`DEBT_REMINDER` không tắt được vì tắt nó là tắt cơ chế đòi nợ của người khác đối với mình —
một công tắc mà người được lợi không phải người bấm. Chống làm phiền ở đây đã có cách khác và
đã chốt từ trước: **giới hạn tần suất một lần mỗi ngày cho mỗi cặp người** (Mục 7.7 spec gốc).

Giới hạn tần suất đó **không** thuộc cổng thông báo — nó nằm ở endpoint nhắc nợ, vì nó là luật
nghiệp vụ chứ không phải luật vận chuyển. Cổng không biết và không cần biết.

---

## 7. Cô lập lỗi

Mục quan trọng nhất của tài liệu. Cổng chạy trong tiến trình API, nên câu hỏi đúng không phải
"thông báo có hỏng không" mà "**hỏng ở đâu thì lan tới đâu**".

### 7.1 Một hàm bọc duy nhất cho mọi điểm gọi (QĐ-14)

`runOnTransactionCommit` **ném lỗi đồng bộ** nếu không có `@Transactional()` đang mở:

```text
Error('No hook manager found in context. Are you using @Transactional()?')
```

Lỗi này ném ra *trước khi* promise của `enqueue` kịp tồn tại, nên `.catch()` đứng sau **không
bắt được**. Nó leo thẳng lên controller và trả `500` cho một API nghiệp vụ hoàn toàn khoẻ
mạnh. Đây là cách tệ nhất mà cổng thông báo có thể hỏng, và nó rình đúng những service **không**
có transaction — như `friendships.service.ts`, nơi tạo lời mời kết bạn chỉ là một `save()`.

Nên không điểm gọi nào được gọi thẳng hook. Tất cả đi qua một hàm trong `NotificationsService`,
và hàm đó nhận **một hàm dựng nội dung (thunk)** chứ không nhận dữ liệu đã dựng sẵn:

```ts
/** Chạy `build` SAU khi dữ liệu chắc chắn nằm trong DB — có transaction hay không cũng đúng. */
notifyAfterCommit(build: () => Promise<EnqueueInput[]>): void {
  const fire = () =>
    void build()
      .then((inputs) => this.enqueueAll(inputs))
      .catch((e) => this.logger.error('Xếp hàng thông báo thất bại', e));
  try {
    runOnTransactionCommit(fire);   // trong @Transactional() → chờ commit
  } catch {
    fire();                          // không có transaction → dữ liệu đã ghi xong, chạy luôn
  }
}
```

Truyền thunk thay vì dữ liệu là để **việc dựng nội dung cũng nằm trong vùng được bọc**. Nếu
điểm gọi tự tra thành viên nhóm hay tên người dùng *trước* khi gọi `notifyAfterCommit(input)`,
thì một truy vấn lỗi ở bước chuẩn bị đó vẫn ném thẳng vào request nghiệp vụ — đúng cái cổng này
sinh ra để chặn. Với thunk, mọi truy vấn phụ nằm sau `.catch`.

Nhánh `catch` không phải chống chế: ở service không có transaction, lệnh `save()` đứng trước đã
commit xong khi nó trả về, nên "chạy luôn" và "chạy sau commit" là cùng một thời điểm. Đây cũng
đúng là khuôn của [`LedgerService.appendAfterCommit`](../../../backend/src/modules/ledger/ledger.service.ts#L60-L67).

**Transaction lồng nhau** thì hook bắn theo transaction **ngoài cùng** — `propagation` mặc định
của `typeorm-transactional` là `REQUIRED`, hàm trong tham gia vào transaction của hàm ngoài.
Đây là hành vi đúng: `settlements` gọi `expenses.lockActiveExpenses` bên trong transaction của
nó, và thông báo chỉ nên bắn khi *toàn bộ* việc thanh toán đã commit, không phải khi riêng phần
khoá khoản chi xong. Ghi lại ở đây để sau này không ai "sửa" nó thành sai.

### 7.2 Bốn lớp chặn

| Lớp | Vị trí | Chặn được gì |
|---|---|---|
| **1. Sau commit** | `notifyAfterCommit` (QĐ-14) | Thông báo không thể rollback dữ liệu nghiệp vụ. Transaction hỏng thì callback không chạy, nên cũng không có thông báo về dữ liệu đã biến mất. Và bản thân việc đăng ký hook cũng không ném được lỗi ra ngoài |
| **2. Không `await` + `.catch`** | Bên trong `notifyAfterCommit` | `enqueue` hỏng thì client vẫn nhận `201`. Lỗi đi vào log, không đi vào response |
| **3. `try/catch` + `finally`** | Quanh toàn bộ thân `drain()` | Adapter ném lỗi thì vòng lặp dừng, ghi log, cờ được nhả. Lượt cron sau chạy lại bình thường |
| **4. `try/catch` quanh thân cron tick** | `@Cron` handler | **Thiếu lớp này là chết tiến trình.** Lỗi ném ra từ một `@Cron` async không ai bắt sẽ thành `unhandledRejection`, và Node mặc định cho tiến trình thoát |

### 7.3 Lưới cuối

Thêm vào `main.ts`:

```ts
process.on('unhandledRejection', (reason) => logger.error('Unhandled rejection', reason));
```

Ba dòng, và nó phủ cả những điểm gọi `enqueue` mà người viết sau này quên mất `.catch`. Không
phải lý do để bỏ qua bốn lớp trên — là lưới cuối, không phải lớp thay thế.

### 7.4 Thiếu credential Firebase

Adapter PUSH khởi tạo `firebase-admin` khi module lên. Thiếu hoặc sai credential thì **không
ném lỗi**: ghi WARN một lần lúc khởi động, tự đánh dấu mình không sẵn sàng, và mọi delivery
gửi tới nó thành `FAILED` với `last_error = 'PUSH_ADAPTER_UNAVAILABLE'`.

Trái với quy ước "thiếu biến môi trường thì chặn khởi động" ở `env.validation.ts`, và cố ý
trái: dựng môi trường dev, chạy test tích hợp, hay deploy một bản chỉ dùng API không nên đòi
tài khoản Firebase. `FIREBASE_SERVICE_ACCOUNT_JSON` khai `Joi.string().optional()`.

### 7.5 Những gì vẫn giết được tiến trình — nói thẳng

Bốn lớp trên không phải bất khả xâm phạm. Ba đường còn lại, và cách chặn:

1. **Hết bộ nhớ khi broadcast.** Nạp 50.000 dòng vào RAM một lượt là hết bộ nhớ thật. Chặn
   bằng `LIMIT 500` trong vòng rút cạn và chia mẻ 1.000 khi `INSERT` — đã nằm trong thiết kế,
   nhưng nó là *ràng buộc*, không phải tối ưu, nên không được bỏ khi refactor.
2. **Điểm gọi mới quên `.catch`.** Lưới ở 7.3 biến nó từ sập tiến trình thành một dòng log.
3. **Cron chạy đè khi một lượt treo.** Cờ `isDraining` chặn, nhưng cờ chỉ đúng nếu `finally`
   luôn nhả. Có một test riêng cho đúng điều này (Mục 11).

---

## 8. Giới hạn đã biết

Nêu ở đây để người đọc không phải tự suy ra, và để người bảo vệ đồ án trả lời được khi bị hỏi.

### 8.1 Cửa sổ giữa commit và lúc ghi dòng

QĐ-2 đẩy việc ghi `notifications` ra **sau** commit. Hệ quả: nếu tiến trình chết đúng khoảnh
khắc giữa commit và `INSERT`, thông báo mất vĩnh viễn và không để lại dấu vết.

Cửa sổ cỡ micro giây và không có I/O mạng xen vào. Quan trọng hơn, hướng hỏng này **đúng
chiều**: mất một thông báo nhẹ hơn hẳn việc bắn thông báo về dữ liệu đã rollback — đó chính là
cái giá đã cân và chấp nhận. Cách chữa nếu về sau cần thật: một lượt quét đối soát so các
settlement/expense gần đây với dòng thông báo tương ứng. Chưa làm.

### 8.2 Các giới hạn còn lại

| Giới hạn | Hệ quả thực tế |
|---|---|
| Cron chạy chung tiến trình API | Broadcast lớn chiếm CPU của API trong vài giây. Ở quy mô đồ án là không đo được |
| Không có màn xem delivery `FAILED` | Muốn biết vì sao một người không nhận được thì phải truy vấn SQL. Cột `last_error` tồn tại chính vì thế |
| Chỉ Android | iOS cần APNs key; bảng và mã không phải sửa, chỉ là cấu hình chưa có |
| Chưa có email | Bảng kênh đã để chỗ, adapter thì chưa |
| `notifications` không có job dọn | Bảng phình dần. Ở quy mô này là không đáng kể; khi cần thì xoá dòng `read_at` cũ hơn 90 ngày |

---

## 9. API

Tiền tố theo cấu hình hiện có: `/api/v1`.

### 9.1 Người dùng

| Method | Đường dẫn | Việc |
|---|---|---|
| `GET` | `/notifications` | Hộp thư, phân trang bằng cursor theo [`common/pagination`](../../../backend/src/common/pagination/) |
| `GET` | `/notifications/unread-count` | Số cho huy hiệu trên chuông |
| `POST` | `/notifications/:id/read` | Đánh dấu một thông báo đã đọc |
| `POST` | `/notifications/read-all` | Đánh dấu tất cả |
| `GET` | `/notification-settings` | Các cổng đang bật × danh mục loại, kèm trạng thái hiện tại và cờ `mandatory` |
| `PUT` | `/notification-settings` | Body `{ items: [{ channelKey, type, enabled }] }`, upsert — bọc trong object vì `ValidationPipe` không kiểm gọn được mảng ở gốc |
| `POST` | `/device-tokens` | Body `{ token, platform }`, upsert theo `token` |
| `DELETE` | `/device-tokens/:token` | Gọi khi đăng xuất |

`GET /notification-settings` trả cả `mandatory` để màn hình hiện công tắc `DEBT_REMINDER` ở
trạng thái bật và khoá, kèm lời giải thích — thay vì giấu nó đi. Người dùng nên thấy mình đang
nhận gì, kể cả thứ không tắt được.

`PUT` với `enabled: false` cho loại `mandatory` → `400 NOTIFICATION_TYPE_MANDATORY` qua
[`BusinessException`](../../../backend/src/common/exceptions/business.exception.ts) theo đúng
khuôn mã lỗi đang dùng. Vòng rút cạn **cũng** bỏ qua dòng tắt cho loại bắt buộc nếu có — hai
lớp cho cùng một luật, vì một dòng dữ liệu rác không được phép làm tắt thông báo nhắc nợ.

### 9.2 Quản trị

Dùng `@UseGuards(JwtAuthGuard, AdminGuard)` như [`admin-share-channels.controller.ts`](../../../backend/src/modules/admin/admin-share-channels.controller.ts).

| Method | Đường dẫn | Việc |
|---|---|---|
| `GET` | `/admin/notification-channels` | Cả cổng đang tắt, để bật lại được |
| `POST` | `/admin/notification-channels` | `key` không có adapter → `400 NOTIFICATION_CHANNEL_NO_ADAPTER` |
| `PATCH` | `/admin/notification-channels/:id` | Đổi `label`, `enabled`, `sortOrder` |
| `POST` | `/admin/notifications/broadcast` | Body `{ title, body }` → xếp hàng `SYSTEM_ANNOUNCEMENT` cho mọi người dùng |

`POST /admin/notifications/broadcast` thay khối placeholder **"Đẩy thông báo"** ở Mục 7.10 spec
gốc. Nó trả về ngay số người nhận đã xếp hàng, không chờ gửi xong — cùng một nguyên tắc với
luồng nghiệp vụ.

Ba chi tiết riêng của broadcast, vì nó không đi theo luồng nghiệp vụ nào:

- **Cố ý KHÔNG bọc cả đợt trong một transaction.** Ghi được 499 dòng rồi dòng thứ 500 hỏng mà
  phải rollback cả 499 là đổi một hỏng nhỏ lấy một hỏng to. Broadcast là loại việc mà **thành
  công một phần tốt hơn hẳn thất bại toàn phần** — 499 người nhận được tin vẫn hơn 0 người.
  Đây cũng chính là nguyên tắc "hướng hỏng đúng chiều" đã đặt ở Mục 8.1, áp dụng nhất quán.
- **Chia mẻ 1.000, mỗi mẻ độc lập, đi qua đúng đường `enqueue`.** Đọc id người dùng theo con trỏ
  (`WHERE id > $cuối ORDER BY id LIMIT 1000`) — mỗi lúc chỉ giữ ≤1.000 id trong bộ nhớ, đó là cái
  ràng buộc ở Mục 7.5(1) cần giữ — rồi gọi lại chính `enqueue` đã có, thay vì viết thêm một đường
  ghi thứ hai chỉ cho broadcast. Một mẻ hỏng thì ghi log rồi **chạy tiếp mẻ sau**, không bỏ cả đợt.
  Phản hồi trả về số dòng ghi được **thật**, không phải số dự kiến.
- **Không xây chống trùng cho nó.** Admin bấm hai lần thì ra hai đợt thông báo. Đây là thao tác
  thủ công, hiếm, do một người có quyền cao thực hiện — chặn bằng cách khoá nút ở màn quản trị
  sau cú bấm đầu là đủ. Dựng `Idempotency-Key` cho một endpoint như vậy là xây hạ tầng cho một
  ca mà người bấm tự nhìn thấy ngay khi nó xảy ra.

Hệ quả cần biết: mẻ `notifications` ghi xong mà mẻ `notification_deliveries` hỏng thì người
dùng thấy tin trong hộp thư nhưng không nhận push. Đây là xuống cấp lành — mất tiếng chuông,
không mất thông tin — và nhất quán với QĐ-7.

---

## 10. Đường nâng cấp

Một hiểu nhầm cần chặn trước: **thiết kế hiện tại đã là một hàng đợi rồi.** Bảng
`notification_deliveries` với `PENDING` cộng câu nhận việc `FOR UPDATE SKIP LOCKED` chính là
mẫu hàng đợi chuẩn trên Postgres. Lên BullMQ **không phải** đi "từ không-queue sang có-queue",
mà chỉ đổi **ai gọi `drain()`** — hôm nay là cron trong tiến trình API, sau là một worker riêng.
Bốn bảng, câu nhận việc, phân loại lỗi, backoff, TTL và QĐ-13 đều giữ nguyên.

Và cũng không phải *số người dùng* buộc phải đổi, mà là một trong ba dấu hiệu dưới đây. Số
người dùng chỉ là thứ dẫn tới chúng. Tương tự, phần gom mẻ ở QĐ-16 **không** phải lối tắt sẽ
phải gỡ — nó đúng ở mọi quy mô, có Redis rồi thì một vòng lặp 500 lượt đi về vẫn chậm y như cũ.

Ghi `ponytail:` tại chỗ trong mã, gom lại ở đây:

| Chỗ | Trần hiện tại | Nâng cấp khi |
|---|---|---|
| Cron + bảng làm hàng đợi | Một tiến trình, trễ ~0 nhờ gọi trực tiếp nhưng không có dead-letter, không có bảng điều khiển | **Một trong ba dấu hiệu**: (a) broadcast chiếm CPU làm API chậm **đo được**; (b) chạy từ 2 instance backend trở lên — cờ `isDraining` chỉ đúng trong một tiến trình, dù `SKIP LOCKED` vẫn chặn gửi trùng; (c) cần dead-letter và chạy lại job hỏng bằng giao diện thay vì SQL. Khi đó chuyển sang BullMQ, chỉ thay lớp gọi `drain()` |
| Broadcast chạy trong tiến trình API | Vòng rút cạn xử lý N dòng liên tục, chia sẻ CPU với request khác qua các điểm `await` giữa mỗi mẻ 500 | **Một lần broadcast có trên 10.000 người nhận push** (sau khi đã lọc theo `notification_preferences`, Mục 4.4), hoặc đo được API chậm rõ rệt lúc broadcast chạy → đổi `drain()` cho riêng job broadcast: đẩy một job `BROADCAST` vào BullMQ, một worker riêng ăn dần. Redis đã có trong `docker-compose`, chỉ còn thiếu client (`bullmq` + `ioredis`). Các loại thông báo khác (không phải broadcast) không cần đổi, vì chúng không bao giờ đạt quy mô đó |
| Fan-out từng token | 500 token mỗi lệnh gọi | Broadcast vượt ~50.000 người → đổi sang FCM topic |
| Cửa sổ ở Mục 8.1 | Mất thông báo im lặng khi tiến trình chết đúng lúc | Có bằng chứng xảy ra thật → thêm lượt quét đối soát |
| Không dọn bảng | Phình dần | Bảng vượt vài triệu dòng → cron xoá dòng đã đọc cũ hơn 90 ngày |

---

## 11. Kiểm thử

Test viết trước theo lối đang dùng trong repo, và mỗi test dưới đây ứng với một **hành vi** đã
nêu ở trên chứ không phải với một hàm.

**Đơn vị — thuần, không DB:**

- `classifyPushError` ba nhánh, có cả ca **mã lỗi lạ → `PERMANENT`** (Mục 5.1).
- Bảng backoff: `attempts` 0→4 cho ra đúng 5 mốc; `attempts = 5` cho ra `FAILED`.
- Giải nghĩa cấu hình: không có dòng → mặc định của loại; có dòng `enabled = false` → tắt; dòng
  `enabled = false` cho loại `mandatory` → **vẫn gửi**.
- `expires_at` tính đúng theo loại; delivery quá hạn → `EXPIRED`, không gọi adapter.
- `notification.read_at` đã có giá trị → delivery `SKIPPED`, **không** gọi adapter, không ghi
  `last_error` (QĐ-13). Thử cả ca lần gửi **đầu tiên** đọc trước, không chỉ ca đang retry.

**Đơn vị — vòng rút cạn với adapter giả:**

- Lỗi `DEAD_TOKEN` → dòng `device_tokens` bị xoá, delivery `FAILED`, **không** retry.
- Lỗi `PERMANENT` → `FAILED` ngay, log ERROR, `attempts` không tăng tiếp.
- Lỗi `TRANSIENT` → `attempts++`, `next_attempt_at` lùi đúng mốc.
- Một người hai token, một token hỏng vĩnh viễn một token tốt → `SENT`, và token hỏng bị xoá.
- **Adapter ném lỗi đồng bộ → `isDraining` vẫn về `false`** (Mục 7.2 lớp 3). Thiếu test này là thiếu
  đúng cái bẫy nguy hiểm nhất: cổng ngừng gửi vĩnh viễn mà không báo gì.

**Tích hợp — có Postgres thật (`jest.integration.config.js`):**

- Transaction nghiệp vụ **rollback** → không có dòng `notifications` nào. Đây là test của QĐ-2.
- `notifyAfterCommit` gọi từ một service **không có** `@Transactional()` → không ném lỗi, thông
  báo vẫn được xếp hàng. Đây là test của QĐ-14, và nó phải chạy qua `friendships.service` thật
  chứ không qua một service giả, vì chính sự vắng mặt của decorator ở đó mới là thứ cần kiểm.
- Adapter ném lỗi → `POST /groups/:id/expenses` vẫn trả `201`. Đây là test của nguyên tắc chính.
- `POST /device-tokens` cùng một token từ hai tài khoản → chỉ một dòng, `user_id` là người sau.
- `PUT /notification-settings` tắt loại bắt buộc → `400 NOTIFICATION_TYPE_MANDATORY`.
- Broadcast 1.000 người → đúng 1.000 dòng `notifications`, đúng 2 lệnh gọi `sendEach`, và
  **đếm số câu lệnh SQL** đã chạy: phải là hằng số nhỏ, không tỉ lệ với 1.000 (QĐ-16). Đây là
  cách duy nhất bắt được lỗi `repo.save(mảng)` — nó cho kết quả đúng, chỉ chậm gấp trăm lần.
- Nhận việc xong mà **giả lập tiến trình chết** trước khi gửi → dòng vẫn `PENDING`, `attempts`
  đã tăng, `next_attempt_at` ở mốc kế tiếp, và lượt drain sau lấy lại được. Đây là test của
  QĐ-15, và là thứ thay cho việc phải có trạng thái `SENDING` + job dọn dòng kẹt.
- Broadcast mà **một mẻ `INSERT` hỏng** → các mẻ còn lại vẫn ghi, phản hồi trả về số thật nhỏ
  hơn tổng số người, có dòng log nêu mẻ nào hỏng. Đây là test của quyết định không rollback cả
  đợt (Mục 9.2) — thiếu nó thì một lần refactor "cho sạch" sẽ bọc lại transaction và không ai
  biết.

---

## 12. Ảnh hưởng tới tài liệu và mã hiện có

**Spec hệ thống** (áp dụng sau khi tài liệu này được duyệt):

| Mục | Sửa gì |
|---|---|
| 7.7 | Thay mô tả chung bằng tham chiếu tới tài liệu này; ghi rõ in-app không tắt được (QĐ-8) |
| 7.10 | Bỏ nhãn "đang phát triển" ở khối **Đẩy thông báo**; ghi rõ admin cấu hình được cổng |
| 8 | Sơ đồ đang vẽ `Notification Worker` là hộp riêng — sửa thành tiến trình chung, kèm lý do |
| 11 | Dòng "Tính sẵn sàng" hiện nói *worker chết thì job vẫn nằm trong hàng đợi* — đúng, nhưng hàng đợi đó giờ là bảng Postgres chứ không phải Redis |
| 13 | Thêm tiêu chí: gửi thông báo hỏng không làm hỏng ghi nghiệp vụ |
| 15 | Mục "tách `notifications` thành service độc lập" nối tới Mục 10 ở đây |

**Mã hiện có:**

| File | Sửa gì |
|---|---|
| [`friendships.service.ts:50`](../../../backend/src/modules/friendships/friendships.service.ts#L50) | **Không sửa gì.** Cài đặt thật của `FriendNotificationDispatcher` gọi `notifyAfterCommit` — hàm đồng bộ trả `void` — nên `await dispatcher.notify...` resolve ngay, không chờ Google. Hàm này không có `@Transactional()`, và chính nhánh `catch` của QĐ-14 là thứ cho phép nó chạy an toàn. Sửa file này chỉ để bỏ một chữ `await` vô hại là tăng diff mà không giảm rủi ro |
| [`expenses.service.ts:132`](../../../backend/src/modules/expenses/expenses.service.ts#L132) | Điểm cắm **đã có sẵn**: `dispatchNotificationAsync({ type: 'EXPENSE_CREATED', ... })` hiện chỉ `setTimeout` ghi log (`TODO(notifications)`), và nằm **sau** khối kiểm `Idempotency-Key` replay ở dòng 81-84 — đúng chỗ Phụ lục A.3 yêu cầu. Thay bằng `notifyAfterCommit`. Lời gọi `EXPENSE_UPDATED` ở dòng 283 cũng thay bằng `notifyAfterCommit` — loại này thuộc Mục 6.6 (11 loại) |
| [`noop-friend-notification-dispatcher.provider.ts`](../../../backend/src/modules/friendships/providers/noop-friend-notification-dispatcher.provider.ts) | Thay bằng cài đặt thật gọi `NotificationsService.enqueue`. Interface `FriendNotificationDispatcher` giữ nguyên — nó đã đặt đúng chỗ từ đầu |
| `main.ts` | Thêm lưới `unhandledRejection` (Mục 7.3) |
| `env.validation.ts` | Thêm `FIREBASE_SERVICE_ACCOUNT_JSON` **optional** (QĐ-11) |
| `app.module.ts` | Đăng ký `ScheduleModule.forRoot()` + `NotificationsModule` |
| *(quy ước cho cả module mới)* | Ghi nhiều dòng **phải** dùng `repo.insert(mảng)` hoặc raw `INSERT ... SELECT`, **không** `repo.save(mảng)` (QĐ-16). Repo hiện dùng `repo.save(...)` ở khắp nơi — đúng, vì toàn ghi một dòng — nên viết theo quán tính là bẫy có thật |

**Mobile:** thêm `firebase_messaging`; đăng ký token sau đăng nhập và khi token xoay vòng, xoá
khi đăng xuất; chuông + màn hộp thư; mục cài đặt thông báo trong Hồ sơ; `data` payload nối vào
`go_router` để bấm thông báo là mở đúng nhóm/khoản thanh toán.

**Chỉ đánh dấu đã đọc khi người dùng chủ động bấm** — mở màn hộp thư không tính. Hoặc bấm vào
một thông báo cụ thể (`POST /notifications/:id/read`), hoặc bấm nút "Đánh dấu đã đọc tất cả"
(`POST /notifications/read-all`). Đây là quy ước của GitHub, Plane, Gmail, và nó có lý do:
huy hiệu chưa đọc là **danh sách việc chưa xử lý**, không phải danh sách thứ chưa lướt qua.
Tự xoá nó khi người dùng chỉ liếc vào là phá mất đúng công dụng duy nhất của nó.

Hệ quả cho QĐ-13: nó chỉ chặn push ở những ca người dùng **thật sự đã bấm đọc**, không chặn ca
lướt qua rồi thoát. Đúng như vậy mới phải — lướt qua mà không bấm nghĩa là chưa xử lý, nên cú
push nhắc lại là có ích chứ không phải làm phiền. QĐ-13 vì thế phủ ít ca hơn tôi tưởng lúc
đầu, và đó không phải điều cần sửa.

Thông báo nhận được khi **đang mở app** hiển thị bằng banner trong app và cập nhật huy hiệu
chuông — **không** thêm `flutter_local_notifications`. Lúc app chạy nền hoặc đã tắt, FCM tự
hiện thông báo hệ thống, không cần plugin nào.

---

## 13. Phân gói công việc

| Gói | Nội dung | Phụ thuộc |
|---|---|---|
| **G3-3a** | 5 migration + entity + `NotificationsModule` khung + API cấu hình người dùng + API device token | — |
| **G3-3b** | `enqueue`, vòng rút cạn, `classifyPushError`, backoff, TTL, cron, adapter PUSH (`firebase-admin`) | G3-3a |
| **G3-3c** | Cắm vào các điểm phát: friendships, expenses, settlements, nhắc nợ | G3-3b |
| **G3-3d** | API quản trị cổng + broadcast; gỡ placeholder Mục 7.10 | G3-3b |
| **G3-3e** | Mobile: token, hộp thư, màn cài đặt, deep link | G3-3a (chạy song song được với 3b–3d) |

G3-3a và G3-3e chạy song song được vì hợp đồng API đã chốt ở Mục 9.

---

## Phụ lục A — Sơ đồ tuần tự kiểm chứng

Năm luồng dưới đây được vẽ **sau khi thiết kế đã xong**, để soi lại một lượt. Việc vẽ đã phơi
ra bốn lỗ hổng; cả bốn đã được vá và các sơ đồ dưới đây phản ánh bản đã vá:

| # | Lỗ hổng phát hiện khi vẽ | Đã vá ở |
|---|---|---|
| 1 | `runOnTransactionCommit` ném lỗi ngoài `@Transactional()` → giết API kết bạn | QĐ-14, Mục 7.1 |
| 2 | Không nói rõ khi nào client đánh dấu đã đọc → QĐ-13 có thể hiểu hai cách | Mục 12 (mobile) — chỉ đánh dấu khi người dùng chủ động bấm, theo quy ước GitHub/Plane |
| 3 | Broadcast ghi N dòng không nói rõ hỏng giữa chừng thì sao | Mục 9.2 — `INSERT ... SELECT` chia mẻ, mẻ hỏng thì bỏ qua và chạy tiếp, **không** rollback cả đợt |
| 4 | Transaction lồng nhau: hook bắn theo transaction nào? | Mục 7.1 (đúng sẵn, chỉ ghi lại) |

### A.1 Đường chạy chính — tạo khoản chi

```mermaid
sequenceDiagram
    autonumber
    participant A as 📱 Máy A
    participant API as API (NestJS)
    participant DB as Postgres
    participant DP as Dispatcher<br/>(cùng tiến trình)
    participant FCM as ☁ FCM
    participant B as 📱 Máy B

    A->>API: POST /groups/:id/expenses
    rect rgb(235, 245, 255)
        Note over API,DB: @Transactional()
        API->>DB: BEGIN
        API->>DB: INSERT expense + shares + ledger
        API->>DB: COMMIT
    end
    API-->>A: 201 Created
    Note over API: hook bị đẩy sang tick sau bằng setImmediate<br/>→ enqueue KHÔNG chạy dòng nào trên tick của request

    DP->>DB: ① INSERT notifications ... VALUES (...), (...) RETURNING id
    DP->>DB: ② INSERT deliveries SELECT ... LEFT JOIN preferences
    DP->>DP: void drain() — isDraining = true
    DP->>DB: ③ UPDATE ... FOR UPDATE SKIP LOCKED ... RETURNING * (nhận việc, tự commit)
    DP->>DB: ④ SELECT device_tokens WHERE user_id = ANY(...)
    Note over DP,DB: từ đây KHÔNG giữ connection nào
    DP->>FCM: sendEach (≤500 tin)
    FCM-->>DP: tất cả thành công
    DP->>DB: ⑤ UPDATE status='SENT' WHERE id = ANY(...)
    DP->>DB: nhận việc tiếp → rỗng → thoát vòng
    DP->>DP: isDraining = false (finally)
    FCM-->>B: 🔔 push
```

Hai điều đáng đọc kỹ:

**Hook chạy ở tick sau, không phải đồng bộ.** `typeorm-transactional` bọc việc bắn hook trong
`setImmediate`:

```js
result = await cb();                        // thân @Transactional() + COMMIT
setImmediate(() => hook.emit('commit'));    // ← đẩy sang tick sau
return result;                              // trả về NGAY
```

Nên `enqueue` không chạy **một dòng nào** trên tick của request — kể cả phần đồng bộ trước
`await` đầu tiên. Luồng nghiệp vụ không chia CPU với thông báo, không chỉ là không chờ nó.

**Toàn bộ mẻ 500 tốn 5 câu lệnh**, đánh số ①–⑤ trong hình, không phải 500 (QĐ-16). Và câu ③
tự commit xong mới gọi FCM, nên không có connection nào bị giữ qua mạng (QĐ-15).

### A.2 Lỗi thoáng qua → retry → bị QĐ-13 chặn

```mermaid
sequenceDiagram
    autonumber
    participant DP as Dispatcher
    participant CR as ⏱ Cron 30s
    participant DB as Postgres
    participant FCM as ☁ FCM
    participant A as 📱 Máy A (người bị nhắc nợ)

    Note over DP: T+0 · B nhắc nợ A → delivery PENDING
    DP->>FCM: send (lần 1)
    FCM-->>DP: ❌ 503 UNAVAILABLE → TRANSIENT
    DP->>DB: attempts=1, next_attempt_at = +30s

    CR->>DP: T+30s · drain() → lần 2 ❌
    CR->>DP: T+2m30s · drain() → lần 3 ❌
    CR->>DP: T+12m30s · drain() → lần 4 ❌

    rect rgb(255, 245, 230)
        Note over A,DB: T+15m · A tự mở app
        A->>DB: GET /notifications → thấy "B nhắc nợ bạn"
        A->>DB: POST /notifications/read-all (mở màn là đã đọc)
        DB->>DB: UPDATE read_at = now()
    end

    CR->>DP: T+42m30s · drain() (lần 5)
    DP->>DB: SELECT PENDING JOIN notifications
    DP->>DP: read_at IS NOT NULL → QĐ-13
    DP->>DB: UPDATE status = SKIPPED
    Note over DP,FCM: ❌ KHÔNG gọi FCM —<br/>không "ting" cho việc A đã đọc 27 phút trước
```

### A.3 Tạo khoản chi khi mất mạng, rồi đồng bộ (và gửi lại)

```mermaid
sequenceDiagram
    autonumber
    participant A as 📱 Máy A
    participant OB as Outbox (Hive)
    participant API as API
    participant DB as Postgres
    participant DP as Dispatcher

    rect rgb(250, 235, 235)
        Note over A,OB: T0 · MẤT MẠNG
        A->>OB: enqueueCreate + sinh Idempotency-Key K1
        Note over API: Server không biết gì<br/>→ chưa có thông báo nào tồn tại
    end

    Note over A: T1 · có mạng lại
    OB->>API: POST .../expenses · Idempotency-Key: K1
    rect rgb(235, 245, 255)
        API->>DB: BEGIN
        API->>DB: SELECT idempotency_keys K1 → chưa có
        API->>DB: INSERT expense + K1
        API->>DB: COMMIT
    end
    API-)DP: notifyAfterCommit ✅ thông báo lần 1
    API--xOB: 201 nhưng mạng đứt giữa chừng
    Note over OB: không nhận được phản hồi → giữ lại, thử lại

    OB->>API: POST lại · CÙNG Idempotency-Key: K1
    rect rgb(235, 245, 255)
        API->>DB: BEGIN
        API->>DB: SELECT K1 → ĐÃ CÓ → return bản cũ
        API->>DB: COMMIT (rỗng)
    end
    Note over API,DP: return sớm TRƯỚC dòng notifyAfterCommit<br/>→ ❌ không thông báo lần hai
    API-->>OB: 201 (bản ghi cũ)
```

`expires_at` tính tại **T1**, không phải T0: với hệ thống, sự kiện chỉ thật sự xảy ra lúc đồng
bộ, nên dù A offline hai ngày thì thông báo tới các thành viên khác vẫn còn nguyên hạn dùng.

Luồng này chỉ đúng khi `notifyAfterCommit` đặt **sau** khối kiểm replay ở
[expenses.service.ts:81-84](../../../backend/src/modules/expenses/expenses.service.ts#L81-L84).
Đặt trước là bắn trùng mỗi lần hàng đợi gửi lại.

### A.4 Transaction rollback

```mermaid
sequenceDiagram
    autonumber
    participant A as 📱 Máy A
    participant API as API
    participant DB as Postgres
    participant DP as Dispatcher

    A->>API: POST .../expenses (chia tiền không khớp tổng)
    rect rgb(255, 235, 235)
        API->>DB: BEGIN
        API->>API: computeSharesOrThrow → BusinessException
        API->>DB: ROLLBACK
    end
    Note over API,DP: hook commit KHÔNG chạy khi rollback
    API-->>A: 400 INVALID_SPLIT
    Note over DB: 0 dòng notifications · 0 dòng deliveries
```

### A.5 Broadcast của admin

```mermaid
sequenceDiagram
    autonumber
    participant AD as 👤 Admin
    participant API as API
    participant DB as Postgres
    participant DP as Dispatcher
    participant FCM as ☁ FCM

    AD->>API: POST /admin/notifications/broadcast
    rect rgb(240, 240, 240)
        Note over API,DB: KHÔNG transaction bao ngoài —<br/>thành công một phần > thất bại toàn phần
        loop mỗi mẻ 1.000 người
            API->>DB: INSERT notifications SELECT ... FROM users (QĐ-8)
            API->>DB: INSERT deliveries SELECT ... WHERE preference bật
            Note over API: mẻ hỏng → log + chạy tiếp mẻ sau
        end
    end
    API-->>AD: 202 { inbox: N thật, push: M thật }
    API-)DP: drain()
    loop tới khi hết PENDING
        DP->>DB: SELECT 500
        DP->>FCM: sendEach (500 tin/lệnh)
        DP->>DB: UPDATE SENT
    end
    Note over DP: M = 5.000 → 10 lệnh FCM, vài giây<br/>M > 10.000 → ngưỡng BullMQ ở Mục 10
```
