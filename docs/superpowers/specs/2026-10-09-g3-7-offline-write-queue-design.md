# G3-7 · Hàng đợi thao tác và đồng bộ — Thiết kế

**Ngày:** 2026-10-09 · **Làn:** Mobile (kèm một phần Backend) · **Nguồn:** `docs/superpowers/plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md` (G3-7), Mục 7.4 và 7.14 của đặc tả `2026-09-01-quan-ly-chi-tieu-nhom-design.md`, thiết kế G3-6 `2026-10-04-g3-6-offline-read-design.md`.

**Quy tắc liên quan:** QT-22, QT-23 (thực thi); QT-05, QT-06 (giữ nguyên).

## 1. Phạm vi

Yêu cầu số 2, 3 và 5 của Mục 7.14:
- **Tạo được khoản chi mới khi không có mạng**, hiển thị ngay với dấu hiệu chờ đồng bộ và tham gia số dư tạm tính.
- **Tự động gửi lên** khi có mạng trở lại, không cần người dùng thao tác.
- **Không gửi trùng** khi ứng dụng bị đóng và mở lại giữa chừng.

Kèm theo:
- Sửa / xóa khoản chi **chưa đồng bộ** ngay trên máy.
- Hàng đợi chết cho thao tác bị máy chủ từ chối vì lỗi nghiệp vụ, kèm đề xuất hướng xử lý.
- Lưu **trang nhật ký nhóm mới nhất** để xem khi ngoại tuyến.
- Vá chỗ hở QT-22 ở giao diện thanh toán.

**Ngoài phạm vi:**
- Sửa / xóa khoản chi **đã đồng bộ** khi ngoại tuyến (vẫn bắt buộc có mạng — Mục 2, quyết định 2).
- Xử lý xung đột theo phiên bản (G3-8); màn hình tổng hợp trạng thái đồng bộ (G3-8).
- Đồng bộ khi ứng dụng đã tắt hẳn (Mục 9).
- Khóa chống trùng cho các endpoint ghi khác.
- Đính kèm ảnh hóa đơn khi ngoại tuyến.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | Hàng đợi **chỉ nhận thao tác tạo khoản chi**; mỗi mục mang trường `op` để G3-8 thêm loại khác mà không chuyển đổi dữ liệu | Đúng mục tiêu G3-7; tránh kéo logic xung đột phiên bản / LWW của G3-8 lên sớm. |
| 2 | Khoản chi **đã đồng bộ** chỉ sửa / xóa được khi có mạng; khoản chi **chưa đồng bộ** (trong hàng đợi) sửa / xóa được cả khi ngoại tuyến | Khoản chi đã đồng bộ có thể đã bị người khác dựa vào (thanh toán làm nó `LOCKED`) — sửa ngoại tuyến là xung đột Mức 1 của Mục 7.14. Khoản chi chưa đồng bộ thì máy chủ chưa biết, không ai dựa vào được. |
| 3 | **Một đường ghi:** luôn lưu vào hàng đợi trước rồi mới gửi, kể cả khi có mạng; màn hình đóng ngay, không chờ máy chủ | Phản hồi tức thì; có mạng hay không cùng một cơ chế; ca "máy chủ đã ghi nhưng mất phản hồi" và "app bị tắt giữa lúc gửi" đều được khóa chống trùng xử lý. |
| 4 | **Khóa chống trùng sinh lúc xếp hàng** (= `localId`, 128 bit ngẫu nhiên từ `Random.secure`), không bao giờ sinh lúc gửi (QT-23) | Sinh lúc gửi thì lần gửi lại có khóa khác và máy chủ ghi hai bản. |
| 5 | Ngoại tuyến thì **vô hiệu nút đính kèm ảnh** | Hàng đợi chỉ chứa JSON, không phải quản lý file; ảnh thêm sau qua màn sửa khi có mạng. |
| 6 | **Mỗi mục hàng đợi thuộc về một tài khoản và sống qua đăng xuất:** `clearAll()` không xóa `outbox` / `outbox_dead`; đăng nhập tài khoản khác thì mục của tài khoản trước **chỉ bị ẩn, không bị xóa** — mọi chỗ đọc và bộ gửi lọc theo `ownerUserId` | Đăng xuất lúc ngoại tuyến, hay người khác mượn máy đăng nhập, đều không làm mất khoản chi; người chủ đăng nhập lại là thấy và gửi tiếp. Người dùng khác không gửi hộ được (máy chủ ghi `createdBy` theo token). |
| 7 | Lỗi chia hai loại: **tạm thời** (mất mạng, timeout, 5xx, 429, 401 sau làm mới token) → ở lại `outbox`, thử lại theo đợt, không giới hạn số lần; **nghiệp vụ** (4xx còn lại) → chuyển sang **hàng đợi chết** `outbox_dead` kèm đề xuất xử lý | Không có đường nào tự động bỏ khoản chi. Lỗi nghiệp vụ chỉ hết khi có người đổi trạng thái nhóm, nên phải để người dùng quyết định. |
| 8 | Một mục rơi vào hàng đợi chết **không chặn** các mục sau, kể cả cùng nhóm | Các thao tác tạo khoản chi độc lập nhau; mục chết đã rời `outbox`. |
| 9 | Mục trong hàng đợi chết **hiện trong danh sách nhưng không tính** vào số dư, tổng chi tiêu, tổng tiền kết quả lọc | Máy chủ đã từ chối — đó không phải dữ liệu thật; tính vào thì số tạm tính lệch mãi. |
| 10 | Hàng đợi và hàng đợi chết **nằm trên máy**, không có bản sao trên máy chủ | Máy chủ chỉ thấy từng request riêng lẻ và nhận ra request lặp nhờ `idempotency_keys`. Dead-letter phía máy chủ để gói sau (Mục 9). |
| 11 | Không đồng bộ khi ứng dụng đã tắt hẳn | Cần `workmanager` + khóa giữa các isolate (Hive không an toàn khi hai isolate cùng ghi); iOS không đảm bảo lịch chạy. Yêu cầu số 3 đã thỏa bằng gửi khi mở app / quay lại foreground / có mạng lại. |
| 12 | Không thêm thư viện mới | `Random.secure` đủ để sinh khóa; Hive, Dio, Riverpod, `connectivity_plus` đã có. |

## 3. Phần backend: `Idempotency-Key` cho `POST /groups/:id/expenses`

Dùng bảng `idempotency_keys` đã có (migration `1757700015000-CreateIdempotencyKeys`, `UNIQUE(key)`) — không cần migration mới. Cần thêm entity cho bảng này.

**Hợp đồng:**
- Header `Idempotency-Key` **tùy chọn**, chuỗi 1–128 ký tự; sai định dạng → 400.
- Không có header → hành vi như hiện nay (web và client khác không bị ảnh hưởng).
- Gửi lại cùng khóa, cùng người dùng → **201 với khoản chi đã tạo lần trước** (đọc trạng thái hiện tại từ cơ sở dữ liệu), không ghi thêm gì.
- Khóa đã thuộc về người dùng khác → `409 IDEMPOTENCY_KEY_REUSED`.
- `@ApiHeader` trong Swagger của endpoint.

**Cài đặt:**
1. Controller đọc header, truyền xuống service.
2. Trong transaction của `createExpense`:
   - Tìm `idempotency_keys` theo `key`. Có và đúng `user_id` → trả khoản chi `target_id`. Có nhưng khác `user_id` → 409.
   - Chưa có → tạo khoản chi như cũ, rồi ghi `idempotency_keys(key, user_id, 'EXPENSE', expense.id)` **trong cùng transaction**: hoặc cả hai thành công, hoặc cả hai rollback.
3. **Hai request cùng khóa đến đồng thời:** cả hai cùng không thấy khóa; request sau vi phạm `UQ_idempotency_keys_key`, cả transaction (kể cả khoản chi vừa tạo) rollback. Một hàm bọc **bên ngoài** transaction bắt lỗi `23505` đúng constraint đó, đọc lại khóa và trả khoản chi của request thắng (hoặc 409 nếu khác người dùng). Phải bắt bên ngoài vì transaction đã hỏng thì không truy vấn tiếp được.
4. Nhánh trả kết quả cũ **không** ghi nhật ký và **không** gửi thông báo — hai việc này chỉ chạy ở nhánh tạo mới.
5. Request bị từ chối (lỗi nghiệp vụ) rollback cả dòng khóa → gửi lại cùng khóa sau khi điều kiện thay đổi vẫn tạo được.

## 4. Hàng đợi trên máy (`mobile/lib/core/offline/queue/`)

### 4.1 Lưu trữ

Hai box Hive mới, thêm vào `Boxes.all` (để `HiveLocalStore` mở lúc khởi động) nhưng **loại khỏi `clearAll()`**:

| Box | Key | Giá trị |
|---|---|---|
| `outbox` | `<localId>` | Một thao tác đang chờ gửi |
| `outbox_dead` | `<localId>` | Một thao tác bị máy chủ từ chối |

Một thao tác:

```
{
  localId:     "9f3c…",            // 32 ký tự hex, sinh lúc xếp hàng; đồng thời là Idempotency-Key
  op:          "CREATE_EXPENSE",
  groupId, ownerUserId,
  createdAt:   ISO,                // thứ tự gửi: createdAt rồi localId
  body:        { title, description?, amount, paidByMemberId, spentAt, split },   // đúng request body
  preview:     { id: localId, title, description, amount, paidByMemberId,
                 createdByUserId, spentAt, status: "ACTIVE", shares: [{groupMemberId, amount}] },
  // chỉ có ở outbox_dead:
  errorCode, errorMessage, deadAt
}
```

- `preview` có dạng `ExpenseChange` của G3-6, phần chia lấy từ `computeShares` mà form đã tính — dòng chờ hiển thị và tham gia số dư mà không tính lại.
- Trạng thái "đang gửi" **chỉ giữ trong bộ nhớ**. App bị tắt giữa lúc gửi → lần sau thao tác vẫn nằm trong `outbox`, được gửi lại với cùng khóa, máy chủ trả bản cũ.
- `ownerUserId` lấy từ `userProfileNotifierProvider` (id của người đang đăng nhập).

### 4.2 `OutboxStore`

Bọc hai box, mọi thao tác đọc-ghi đi qua **một khóa tuần tự** (chuỗi `Future` trong bộ nhớ):

| Hàm | Việc |
|---|---|
| `enqueueCreate(groupId, body, preview)` | Sinh `localId`, ghi vào `outbox` |
| `takeForSend()` | Đánh dấu "đang gửi" **rồi mới** đọc thao tác kế tiếp của người đang đăng nhập |
| `updatePending(localId, body, preview)` | Ghi đè tại chỗ, giữ `localId` và `createdAt`; **từ chối** nếu đang gửi hoặc không còn trong `outbox` |
| `remove(localId)` | Xóa khỏi `outbox` hoặc `outbox_dead`; từ chối nếu đang gửi |
| `markDead(localId, code, message)` | Chuyển từ `outbox` sang `outbox_dead` |
| `revive(localId, {body, preview})` | Chuyển từ `outbox_dead` về `outbox`, giữ `localId` (có thể kèm dữ liệu đã sửa) |
| `watch()` | Phát lại khi một trong hai box đổi |

Mọi hàm đọc chỉ trả mục có `ownerUserId` là người đang đăng nhập; mục của tài khoản khác nằm yên trên đĩa, không hiển thị, không gửi, không tính.

**Tranh chấp người sửa – bộ gửi.** Nếu bộ gửi đã gửi bản cũ mà người dùng lưu bản sửa cùng lúc, máy chủ ghi bản cũ, bộ gửi xóa thao tác, bản sửa mất im lặng (gửi lại cũng vô ích vì cùng khóa). Khóa tuần tự cùng thứ tự "đánh dấu đang gửi trước khi đọc" bảo đảm `updatePending` hoặc chạy trọn trước khi bộ gửi lấy thao tác (bản sửa được gửi), hoặc bị từ chối (form giữ dữ liệu, báo "Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.").

### 4.3 Đọc chung với kho G3-6

- `watchExpenses(groupId, filter)` và `watchFinance(groupId)` theo dõi thêm `outbox` và `outbox_dead`; ghép bản đã đồng bộ với `preview` của thao tác cùng nhóm, mỗi dòng mang `syncState`: `synced` / `pending` / `sending` / `dead`.
- **Tính số liệu:** `synced` + `pending` + `sending` được cộng; `dead` **không** cộng — áp dụng cho số dư, tổng chi tiêu, số khoản chi và tổng tiền kết quả lọc.
- Bộ lọc (`applyExpenseFilter`) áp lên cả dòng chờ và dòng chết như dòng thường.
- `isProvisionalProvider(groupId)` = ngoại tuyến **hoặc** `lastSyncFailed` **hoặc** nhóm còn thao tác trong `outbox`.
- `_verify` của `GroupSyncEngine` chỉ đọc box `expenses` → vẫn so đúng phần đã đồng bộ với máy chủ; khi lệch và xóa kho của nhóm thì `outbox` không bị đụng tới.

## 5. Bộ gửi (`mobile/lib/core/offline/sync/`)

### 5.1 `OutboxSender.flush()`

- **Một lượt một lúc:** gọi khi đang có lượt chạy → trả về chính `Future` đó.
- **Điều kiện chạy:** đã đăng nhập và `serverReachable` (cùng điều kiện với `GroupSyncEngine`). Chỉ gửi thao tác có `ownerUserId` là người đang đăng nhập.
- Lần lượt từng thao tác theo `createdAt`, `localId`: `POST /groups/:groupId/expenses` với `body` và header `Idempotency-Key: <localId>`.

| Kết quả | Loại | Xử lý |
|---|---|---|
| 2xx | — | Ghi khoản chi máy chủ trả vào `expenses` (`groupId\|serverId`, dạng `ExpenseChange`), xóa khỏi `outbox`, đánh dấu nhóm cần làm mới |
| Lỗi kết nối, timeout | Tạm thời | Giữ trong `outbox`, **dừng cả lượt** (đang mất mạng) |
| 5xx, 429 | Tạm thời | Giữ trong `outbox`, dừng lượt, hẹn đợt thử lại (5.2) |
| 401 sau khi `AuthInterceptor` đã làm mới token | Tạm thời | Giữ trong `outbox`, dừng lượt (phiên hết hạn) |
| 4xx còn lại | Nghiệp vụ | `markDead` kèm `errorCode` / thông điệp máy chủ, **gửi tiếp** thao tác sau |

- Hết lượt: `refresh(groupId)` cho các nhóm vừa gửi thành công để kéo `revision` mới.
- Bản ghi vào `expenses` mang `revision` 0; lượt `refresh` sau ghi đè theo id. App bị tắt giữa bước ghi `expenses` và bước xóa khỏi `outbox` → lần sau gửi lại cùng khóa, máy chủ trả cùng khoản chi, kết quả vẫn đúng.

### 5.2 Khi nào gửi

| Thời điểm | Gọi |
|---|---|
| Vừa xếp hàng, sửa thao tác đang chờ, hoặc `revive` | `flush()`, không chờ |
| `OfflineShell._syncAll()` (có mạng lại, app quay lại foreground, máy chủ phản hồi lại) | `await flush()` **rồi** `syncMyGroups()` |
| Đăng nhập xong | `_syncAll()` (gửi tiếp mục còn lại của chính người đó) |
| Sau lỗi 5xx / 429 khi thiết bị vẫn có mạng | Hẹn giờ thử lại: 30 giây → 1 phút → 2 phút → 5 phút, giữ ở 5 phút; chỉ chạy khi app ở foreground; về lại 30 giây sau một lần gửi thành công |

Không giới hạn số lần thử với lỗi tạm thời.

### 5.3 Đề xuất xử lý theo mã lỗi

| Mã lỗi | Thông điệp | Hành động đề xuất |
|---|---|---|
| `GROUP_ARCHIVED` | Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến | Nhờ chủ nhóm bỏ lưu trữ rồi **Gửi lại**, hoặc **Bỏ** |
| 403 | Bạn không còn là thành viên nhóm này | **Bỏ** |
| 404 | Nhóm không còn tồn tại | **Bỏ** |
| `INVALID_PAID_BY` | Người trả tiền đã rời nhóm | **Sửa và gửi lại** |
| `INVALID_SPLIT` | Có người chịu đã rời nhóm hoặc phần chia không còn hợp lệ | **Sửa và gửi lại** |
| `INVALID_AMOUNT`, `INVALID_CATEGORY`, 400 khác | Dữ liệu không hợp lệ: \<thông điệp máy chủ\> | **Sửa và gửi lại** |
| Mã khác | \<thông điệp máy chủ\> | **Gửi lại**, **Sửa và gửi lại**, **Bỏ** |

Hành động:
- **Gửi lại:** `revive` nguyên dữ liệu, rồi `flush()`.
- **Sửa và gửi lại:** mở form điền sẵn `body`; lưu → `revive` kèm dữ liệu mới, cùng khóa (máy chủ chưa ghi gì nên an toàn).
- **Bỏ:** bắt buộc xác nhận "Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn." rồi `remove`.

Không có đường nào tự động xóa một thao tác.

## 6. Giao diện

### 6.1 Form tạo khoản chi (`create_expense_screen`)

- **Tạo:** bấm Lưu → `enqueueCreate` → `flush()` không chờ → đóng màn hình. Snackbar: "Đã thêm khoản chi" (có mạng) hoặc "Đã lưu, sẽ đồng bộ khi có mạng" (ngoại tuyến).
- Tham số mới `pendingLocalId` / `deadLocalId`: điền sẵn từ `body` của thao tác; lưu → `updatePending` / `revive`.
- Ngoại tuyến: nút đính kèm ảnh vô hiệu, kèm "Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ".
- Nhóm chưa có `detail|<groupId>` trong kho: "Cần kết nối mạng một lần để tải nhóm này", không cho nhập.
- Sửa khoản chi **đã đồng bộ** giữ luồng gọi API hiện tại.

### 6.2 Tab Khoản chi

| Dòng | Hiển thị | Chạm vào |
|---|---|---|
| Đã đồng bộ | Như hiện nay; ngoại tuyến thì nút Sửa / Xóa vô hiệu kèm "Cần có mạng để sửa khoản chi" | Màn chi tiết như hiện nay |
| Đang chờ | Biểu tượng đồng hồ "Chờ đồng bộ" | Sheet: **Sửa**, **Xóa** (có xác nhận) |
| Đang gửi | Biểu tượng quay "Đang gửi…" | Sheet, hai nút vô hiệu |
| Chết | Viền và chữ đỏ "Chưa lưu được lên máy chủ", số tiền gạch ngang | Sheet: thông điệp + đề xuất + nút theo bảng 5.3 |

Dòng chờ / chết không mở màn chi tiết (màn đó gọi API theo id máy chủ).

### 6.3 Thanh toán (QT-22)

`settlement_plan_screen` đã vô hiệu mọi nút hành động khi ngoại tuyến kèm dòng "Cần có mạng để thực hiện". Nút "Kế hoạch thanh toán" ở `balances_tab` **vẫn mở được** — màn đó chỉ đọc kho, xem gợi ý lúc ngoại tuyến là vô hại. Bổ sung: nút "Gửi yêu cầu" trong sheet tạo yêu cầu vô hiệu khi mất mạng **trong lúc sheet đang mở**, lý do hiện là "Cần có mạng để thực hiện".

### 6.4 Tab Nhật ký — lưu trang mới nhất

Tab hiện chỉ tải một trang (`limit 20, offset 0`).
- Kho: box `groups`, key `ledger|<groupId>` → `{ items, fetchedAt }`. `clearAll()` xóa theo box `groups`; `_purge(groupId)` xóa thêm key này.
- Mở tab: có bản lưu → hiện ngay; đồng thời gọi API, thành công → ghi đè bản lưu.
- Ngoại tuyến hoặc API lỗi: có bản lưu → hiện kèm "Nhật ký cập nhật lúc HH:mm"; chưa có → "Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải."
- Khoản chi chờ đồng bộ không hiện trong nhật ký (nhật ký là bản ghi của máy chủ).

## 7. Cấu trúc file

| File | Nội dung |
|---|---|
| `backend/src/modules/expenses/**` | Header, entity `idempotency_keys`, logic trong `createExpense` và hàm bọc bắt `23505` |
| `mobile/lib/core/offline/storage/local_store.dart` | `Boxes.outbox`, `Boxes.outboxDead`; `clearAll()` bỏ qua hai box này; `ledgerKey(groupId)` |
| `mobile/lib/core/offline/queue/outbox_store.dart` | `OutboxStore`, `OutboxOp` |
| `mobile/lib/core/offline/sync/outbox_sender.dart` | `OutboxSender`, phân loại lỗi, backoff |
| `mobile/lib/core/offline/sync/dead_letter_advice.dart` | Bảng mã lỗi → thông điệp + hành động |
| `mobile/lib/core/offline/cache/*` | Ghép dòng hàng đợi vào repository, `isProvisionalProvider`, `_purge` xóa nhật ký |
| `mobile/lib/core/offline/widgets/offline_shell.dart` | `_syncAll` gọi `flush()` trước |
| `mobile/lib/features/expenses/presentation/create_expense_screen.dart` | Xếp hàng, chế độ sửa thao tác chờ / chết, vô hiệu ảnh |
| `mobile/lib/features/groups/presentation/group_detail_screen.dart` | Dòng chờ / chết, sheet hành động, vô hiệu sửa khi ngoại tuyến |
| `mobile/lib/features/groups/presentation/ledger_tab.dart` | Đọc / ghi bản lưu nhật ký |
| `mobile/lib/features/balances/presentation/*` | Vá QT-22 |
| `mobile/lib/features/auth/presentation/login_screen.dart` | Gọi `_syncAll()` sau đăng nhập (nếu chưa có) |

## 8. Kiểm thử

### 8.1 Backend (tích hợp, Postgres thật, theo hạ tầng `settlements.integration.spec.ts`)

- Gửi cùng `Idempotency-Key` hai lần → một khoản chi, hai response cùng `id` (ca Tầng 2 của đặc tả).
- Hai request song song cùng khóa → một khoản chi, một dòng `idempotency_keys`, không có khoản chi / phần chia rác.
- Gửi lại cùng khóa không ghi nhật ký lần hai, không gửi thông báo lần hai.
- Khóa của người dùng khác → `409 IDEMPOTENCY_KEY_REUSED`.
- Không có header → hành vi như cũ.
- Request bị từ chối (`GROUP_ARCHIVED`) không để lại dòng khóa; bỏ lưu trữ nhóm rồi gửi lại cùng khóa → tạo được.

### 8.2 Mobile — đơn vị

`OutboxStore` (bộ test hợp đồng chạy trên cả `HiveLocalStore` thư mục tạm và `InMemoryLocalStore`):
- Khóa sinh lúc xếp hàng; đọc lại nhiều lần cùng khóa; bộ gửi không sinh khóa mới.
- `updatePending` giữ `localId` và `createdAt`.
- `updatePending` / `remove` bị từ chối khi đang gửi hoặc đã rời `outbox`.
- Tài khoản B đăng nhập → không thấy mục của A ở cả hai box, mục của A vẫn còn trên đĩa; A đăng nhập lại → thấy lại đủ.
- `clearAll()` không đụng `outbox` / `outbox_dead`.

`OutboxSender` (API giả):
- Thứ tự `createdAt`; header `Idempotency-Key` = `localId`.
- 2xx → ghi `expenses`, xóa `outbox`.
- Lỗi kết nối → dừng lượt, mục còn trong `outbox`.
- 5xx → mục còn trong `outbox`; backoff 30 giây → 1 phút → 2 phút → 5 phút, về lại sau thành công.
- 4xx nghiệp vụ → sang `outbox_dead` kèm `errorCode`; mục sau vẫn được gửi.
- Hai `flush()` đồng thời → mỗi mục gửi một lần.
- Chỉ gửi mục của người đang đăng nhập.
- `revive` (có / không kèm dữ liệu sửa) → về `outbox` cùng khóa.

Tính số liệu và kho:
- Số dư, tổng chi tiêu, tổng tiền lọc cộng mục `outbox`, không cộng mục `outbox_dead`.
- Nhóm còn mục chờ → nhãn tạm tính bật.
- `_verify` lệch → xóa kho nhóm, `outbox` còn nguyên.
- Nhật ký: tải thành công → ghi `ledger|<groupId>`; ngoại tuyến → đọc bản lưu; chưa có → trạng thái rỗng; `_purge` xóa key nhật ký.

### 8.3 Mobile — widget (các ca bắt buộc của plan)

1. Tạo khoản chi lúc ngoại tuyến → hiện ngay trong danh sách với dấu hiệu chờ đồng bộ.
2. Có mạng trở lại → tự gửi lên, không cần bấm gì; dòng thành dòng thường.
3. Tạo hai khoản chi ngoại tuyến, dựng lại toàn bộ `ProviderContainer` trên cùng kho (giả lập buộc đóng ứng dụng), bật mạng → mỗi khoản chi gửi đúng **một** lần.
4. Gửi lại cùng một thao tác hai lần với cùng khóa → máy chủ chỉ ghi một bản (phủ bởi 8.1).
5. Nút thanh toán vô hiệu khi ngoại tuyến kèm giải thích — cả nút "Kế hoạch thanh toán" và "Gửi yêu cầu".

Thêm:
- Khoản chi đã đồng bộ, ngoại tuyến → nút Sửa / Xóa vô hiệu kèm giải thích.
- Dòng chờ → sheet Sửa / Xóa; dòng chết → sheet đúng thông điệp và hành động theo mã lỗi.
- Form ngoại tuyến → nút ảnh vô hiệu; nhóm chưa tải → thông báo cần mạng.

### 8.4 Kiểm thủ công bắt buộc (Android thật)

- Chế độ máy bay → tạo 2 khoản chi → **buộc dừng app** trong Cài đặt → mở lại → tắt chế độ máy bay → máy chủ có đúng 2 khoản chi.
- Ngoại tuyến tạo khoản chi → đăng xuất → đăng nhập tài khoản khác (không thấy khoản chi đó) → đăng xuất → đăng nhập lại tài khoản cũ → khoản chi hiện lại và được gửi lên.
- Đọc mã xác nhận khóa chống trùng sinh lúc xếp hàng.

## 9. Rủi ro và giới hạn đã biết

- **Không đồng bộ khi app đã tắt hẳn.** Khoản chi gửi lên lần tới mở app. Muốn chạy nền phải dùng `workmanager` kèm khóa giữa các isolate cho Hive; iOS không đảm bảo lịch chạy.
- **Hàng đợi và hàng đợi chết chỉ nằm trên máy.** Mất máy hoặc gỡ app trước khi đồng bộ thì mất khoản chi chưa gửi. Đường nâng cấp: bảng dead-letter phía máy chủ cho thao tác bị từ chối, chạy lại thủ công từ thiết bị bất kỳ — có thể đi cùng màn trạng thái đồng bộ của G3-8.
- **Dữ liệu chưa gửi của tài khoản trước vẫn nằm trên đĩa** khi tài khoản khác dùng máy — không hiện trên giao diện nhưng file Hive không mã hóa. Chấp nhận vì đó là khoản chi của nhóm mà các thành viên vốn sẽ thấy; muốn chặt hơn thì bật mã hóa box Hive với khóa trong `flutter_secure_storage`.
- **Chỉ endpoint tạo khoản chi có khóa chống trùng.** Các endpoint ghi khác chưa đi qua hàng đợi nên chưa cần; G3-8 thêm khi đưa sửa / xóa vào hàng đợi.
- **Nhóm chưa từng mở trên máy** thì không tạo khoản chi ngoại tuyến được (không có danh sách thành viên).
- **Nhật ký ngoại tuyến chỉ có 20 dòng mới nhất.**
- **Khoản chi tạo ngoại tuyến không có ảnh hóa đơn**; thêm sau qua màn sửa khi có mạng.
