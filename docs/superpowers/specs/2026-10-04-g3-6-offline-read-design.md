# G3-6 · Kho dữ liệu cục bộ và đọc ngoại tuyến — Thiết kế

**Ngày:** 2026-10-04 · **Làn:** Mobile (kèm một phần Backend) · **Nguồn:** `docs/superpowers/plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md` (G3-6), Mục 6.1 và 7.14 của đặc tả `2026-09-01-quan-ly-chi-tieu-nhom-design.md`.

**Quy tắc liên quan:** QT-17, QT-22 (giữ nguyên, không đổi hành vi).

## 1. Phạm vi

Yêu cầu số 1 của Mục 7.14: **xem được dữ liệu đã tải trước đó khi không có mạng** — danh sách nhóm, chi tiết nhóm, khoản chi, số dư — cộng với tìm kiếm và lọc khoản chi chạy được cả khi ngoại tuyến.

Gói này làm theo mô hình **local-first**: mọi màn hình đọc từ kho cục bộ (Hive), có mạng hay không cũng vậy; một bộ đồng bộ chạy nền kéo thay đổi từ máy chủ về kho. Máy chủ vẫn là nguồn sự thật duy nhất — kho cục bộ chỉ là bản sao để hiển thị, mọi thao tác ghi vẫn đi qua máy chủ và các quy tắc nghiệp vụ của nó.

**Ngoài phạm vi:** hàng đợi ghi khi ngoại tuyến và khoản chi "chờ đồng bộ" (G3-7); xử lý xung đột và màn hình trạng thái đồng bộ (G3-8); màn hình tạo thanh toán (chỉ ghi quy tắc ở Mục 2, quyết định 7); lưu ngoại tuyến các dữ liệu khác (nhật ký nhóm, bạn bè, hồ sơ, lời mời).

**Điều kiện tiên quyết.** Plan yêu cầu tài liệu kiến trúc ngoại tuyến của G2-12 được thông qua trước. File ADR đó chưa có, nhưng Mục 7.14 của đặc tả đã ghi "đã chốt" cho công nghệ lưu trữ (Hive), mô hình đồng bộ (đọc theo pull, ghi theo hàng đợi) và cách xử lý xung đột. Nhóm thống nhất coi Mục 7.14 là quyết định đã duyệt; bản phác cấu trúc kho cục bộ — phần duy nhất G2-12 còn thiếu — nằm ở Mục 4 của tài liệu này.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | **Local-first:** mọi màn hình đọc từ Hive, kể cả khi có mạng | Màn hình hiện dữ liệu ngay không chờ request; một luồng đọc duy nhất cho trực tuyến lẫn ngoại tuyến. |
| 2 | **Số liệu tiền cũng tính từ Hive** (số dư, tổng chi tiêu, tổng tiền kết quả lọc), bằng `BigInt`, dùng `computeBalances` có sẵn ở `core/money/money.dart` | Danh sách và số liệu luôn khớp tuyệt đối vì cùng một nguồn. Số dư là hàm thuần trên dữ liệu gốc (Mục 6.1), tính ở đâu cũng ra cùng kết quả nếu đủ dữ liệu. |
| 3 | Lưu **toàn bộ** khoản chi và thanh toán của mỗi nhóm đã mở, không chỉ các trang đã xem | Lọc ngoại tuyến và số dư tự tính chỉ đúng khi đủ dữ liệu. Nhóm 500 khoản chi ≈ 250KB. |
| 4 | Chỉ lưu các trường cần dùng, **không nén** | Dữ liệu chỉ vài MB; nén gzip làm mỗi lần đọc phải giải nén cả khối. Để `ponytail:` ghi đường nâng cấp. |
| 5 | Đồng bộ theo **bộ đếm `revision` của nhóm** do trigger Postgres cấp, không theo `updated_at` | `now()` của Postgres là thời điểm transaction *bắt đầu*: một thay đổi bắt đầu sớm nhưng commit muộn sẽ có `updated_at` nhỏ hơn mốc client đã lưu và bị bỏ sót vĩnh viễn. `revision` cấp trong lúc dòng `groups` bị khóa tới commit nên luôn đúng thứ tự commit. |
| 6 | **Đối chiếu số dư mỗi lần mở nhóm** (khi có mạng): so số dư tự tính với `GET /groups/:id/balances`; lệch thì xóa dữ liệu nhóm trong Hive, đồng bộ lại từ đầu, ghi log | Biến lỗi đồng bộ "sai tiền im lặng" thành lỗi tự sửa và có dấu vết. Không phải sửa backend. |
| 7 | **Tạo thanh toán vẫn bắt buộc có mạng** (QT-22); mở màn tạo thanh toán thì **chạy một lượt đồng bộ trước** rồi mới gợi ý số tiền; QT-17 ở máy chủ chặn cuối | Lệch nhẹ so với Mục 7.14 ("lấy số dư trực tiếp"): số gợi ý vẫn mới vì vừa đồng bộ. Trả thiếu → phần còn lại hiện ở lượt sau; trả thừa → QT-17 từ chối kèm mức tối đa. Không có đường mất tiền. |
| 8 | Tổng tiền ở tab Khoản chi **tính ở máy** | Lệch quy định "không tự cộng ở client" của G2-10 — quy định đó viết khi danh sách còn đến từ server. Nay danh sách và tổng cùng nguồn nên luôn khớp. |
| 9 | Tìm kiếm và lọc chạy **trên Hive**, cùng ngữ nghĩa với backend | Người dùng chọn lọc được cả khi ngoại tuyến. |
| 10 | Dùng `hive_ce` thay `hive` | `hive` 2.2.3 phát hành lần cuối 06/2022, đã bỏ bảo trì; `hive_ce` là bản fork giữ nguyên API Hive v2, vẫn đúng quyết định "dùng Hive" của Mục 7.14. |
| 11 | Phát hiện mạng bằng `connectivity_plus` **kết hợp** kết quả request thật | `connectivity_plus` chỉ biết máy đang nối Wi-Fi/4G hay không, không biết có ra được internet thật. |

## 3. Phần backend

Phần này nằm ngoài thư mục sở hữu của G3-6 (`mobile/lib/core/offline/**`) nhưng là phụ thuộc bắt buộc. Không sửa code module `expenses` và `settlements` — mọi việc gắn số phiên bản đi qua trigger.

### 3.1 Migration `1757700025000-AddGroupRevision`

- `groups.revision bigint NOT NULL DEFAULT 0`
- `expenses.revision bigint NOT NULL DEFAULT 0`, index `(group_id, revision)`
- `settlements.revision bigint NOT NULL DEFAULT 0`, index `(group_id, revision)`
- Hàm trigger `bump_group_revision()`, gắn `BEFORE INSERT OR UPDATE` **cho từng dòng** trên `expenses` và `settlements`:

```sql
UPDATE groups SET revision = revision + 1 WHERE id = NEW.group_id RETURNING revision INTO NEW.revision;
RETURN NEW;
```

- **Gán số cho dữ liệu có sẵn:** đánh số các dòng hiện có của mỗi nhóm theo `created_at, id` (khoản chi và thanh toán chung một dãy), rồi đặt `groups.revision` bằng số lớn nhất của nhóm đó.
- **Thứ tự trong `up()`:** thêm cột → gán số cho dữ liệu có sẵn → tạo hàm và trigger. Tạo trigger trước thì chính lệnh gán số sẽ kích hoạt trigger và đánh số chồng lên.
- `down()` xóa trigger, hàm, index và ba cột.

**Tính chất cần có:**
- Mỗi dòng được ghi nhận một số **riêng**, kể cả khi một câu lệnh sửa nhiều dòng (`lockAllActiveExpenses` khóa N khoản chi → N số khác nhau), vì trigger chạy theo từng dòng.
- Hai transaction cùng ghi vào một nhóm phải chờ nhau ở dòng `groups` cho tới khi transaction trước commit, nên số phiên bản tăng đúng theo thứ tự commit. Ghi vào **các nhóm khác nhau** không chặn nhau.
- Sửa `expense_shares` luôn đi kèm việc ghi lại dòng `expenses` (tăng `version`), nên thay đổi phần chia cũng làm tăng `revision` của khoản chi. Bất biến này phải có ca kiểm thử.

### 3.2 API `GET /groups/:id/changes`

```
GET /groups/:id/changes?since=<int>&limit=<int, mặc định 200, tối đa 500>   [thành viên nhóm]
-> {
     expenses:    ExpenseChange[],     // gồm cả khoản DELETED
     settlements: SettlementChange[],  // mọi trạng thái
     revision:    number,              // client lưu số này làm `since` cho lần sau
     hasMore:     boolean
   }
```

- Chạy trong một transaction `REPEATABLE READ` chỉ đọc để các truy vấn cùng nhìn một snapshot.
- Lấy `R = groups.revision`. Lấy tối đa `limit` số phiên bản nhỏ nhất `> since` từ hợp của hai bảng; gọi số lớn nhất trong đó là `C`. Trả mọi dòng của hai bảng có `since < revision ≤ C`; `revision = C`, `hasMore = C < R`. Không có thay đổi thì trả mảng rỗng, `revision = since`, `hasMore = false`.
- `since = 0` nghĩa là tải toàn bộ.
- `ExpenseChange`: `id, title, description, amount, paidByMemberId, createdByUserId, spentAt, status, shares[{groupMemberId, amount}], revision`.
- `SettlementChange`: `id, payerMemberId, payeeMemberId, amount, status, confirmedAt, revision`.
- Đặt trong module mới `backend/src/modules/sync/**`, dùng lại `JwtAuthGuard` và `GroupMembershipGuard` (param `:id` như mọi endpoint nhóm khác).
- Swagger `@SwaggerDoc` đầy đủ.

## 4. Kho cục bộ (`mobile/lib/core/offline/storage/`)

Dùng `hive_ce` + `hive_ce_flutter`, mở trong `main.dart` trước `runApp`. Giá trị lưu là JSON map, không dùng code-gen adapter.

Bốn box **cố định**, dữ liệu theo nhóm phân biệt bằng tiền tố key `<groupId>|`:

| Box | Key | Giá trị |
|---|---|---|
| `groups` | `list` | `{ items: GroupSummary[] }` — danh sách nhóm của tôi |
| `groups` | `detail\|<groupId>` | Chi tiết nhóm kèm thành viên (`GroupDetail`) |
| `expenses` | `<groupId>\|<expenseId>` | Một `ExpenseChange` |
| `settlements` | `<groupId>\|<settlementId>` | Một `SettlementChange` |
| `sync_meta` | `<groupId>` | `{ revision, lastSyncedAt, lastSyncFailed }` |
| `sync_meta` | `__groups__` | `{ lastSyncedAt, lastSyncFailed }` của danh sách nhóm |

Không dùng một box riêng cho mỗi nhóm: Hive lấy tên box làm tên file (Windows — nơi chạy test — không cho dấu `:`), và đăng xuất phải xóa sạch được mà không cần nhớ đã mở những box nào. Giá trị lưu dạng **chuỗi JSON** để tránh lỗi ép kiểu map lồng nhau khi Hive đọc lại.

Mỗi khoản chi và thanh toán là một key riêng: upsert hay xóa chỉ chạm bản ghi đổi. Hive ghi theo kiểu nối đuôi file — cấu hình `compactionStrategy` để Hive tự dọn sớm; danh sách và chi tiết nhóm chỉ ghi khi nội dung khác bản đang có.

`LocalStore` bọc toàn bộ Hive (`get` / `getByPrefix` / `putAll` / `deleteAll` / `deleteByPrefix` / `clearAll` / `watch`). Ngoài thư mục `storage/` không file nào import Hive.

**Kho thuộc về một tài khoản:** đăng nhập và đăng xuất đều gọi `clearAll()`, để người đăng nhập sau trên cùng máy không thấy dữ liệu của người trước.

## 5. Đồng bộ và repository (`mobile/lib/core/offline/cache/`)

### 5.1 `GroupSyncEngine`

`refresh(groupId, {verify = false})`:
1. Gọi `GET /groups/:id`, ghi `detail:<groupId>`.
2. Lặp `GET /groups/:id/changes?since=<revision đang lưu>` tới khi `hasMore = false`. Mỗi trang: khoản chi `DELETED` → xóa khỏi box; còn lại → upsert; thanh toán → upsert. Lưu `revision` **sau** khi đã ghi xong trang đó.
3. Thành công → `lastSyncedAt = now`, `lastSyncFailed = false`. Lỗi giữa chừng → giữ nguyên dữ liệu đã ghi và `revision` của trang cuối đã ghi xong, đặt `lastSyncFailed = true`.
4. `verify = true`: gọi `GET /groups/:id/balances`, so với số dư tự tính. Lệch → `clearGroup(groupId)`, chạy lại từ bước 1 với `since = 0`, ghi log cảnh báo kèm số lệch.

**Một lượt mỗi nhóm:** gọi `refresh` khi nhóm đó đang có lượt chạy thì trả về chính `Future` đang chạy.

`syncMyGroups()`: gọi `GET /groups`, thay toàn bộ key `list`, rồi `refresh` **từng nhóm** trong danh sách (mỗi nhóm chỉ là một lượt delta, thường rỗng). Nhóm đã rời hoặc bị xóa tự biến mất khỏi danh sách; dữ liệu của nhóm đó chỉ bị xóa khi `refresh` nhận `403`/`404`.

**Bị mất quyền xem nhóm** (`403`/`404` từ `GET /groups/:id`): xóa dữ liệu nhóm đó khỏi Hive và khỏi `list`.

### 5.2 Khi nào gọi `refresh`

| Thời điểm | Gọi |
|---|---|
| Mở màn chi tiết nhóm | `refresh(groupId, verify: true)` |
| App quay lại foreground (`WidgetsBindingObserver`) | `syncMyGroups()` (làm mới mọi nhóm) |
| Vừa tự tạo / sửa khoản chi thành công | `refresh(groupId)` |
| Mỗi 30 giây khi tab Khoản chi hoặc tab Số dư đang hiện | `refresh(groupId)`; dừng khi app xuống nền hoặc rời tab |
| Mạng vừa có lại | `syncMyGroups()` (làm mới mọi nhóm) |
| Mở màn danh sách nhóm / trang chủ | `syncMyGroups()` |

Làm mới mọi nhóm thay vì chỉ "nhóm đang mở" nên không phải theo dõi màn nào đang hiện; chi phí là một request delta mỗi nhóm.

### 5.3 Repository (đọc dạng stream, tự phát lại khi box đổi)

- `GroupsRepository`: `watchMyGroups()`, `watchGroupDetail(groupId)`.
- `GroupFinanceRepository`:
  - `watchExpenses(groupId, ExpenseSearchFilter)` → `{ items, totalAmount, totalCount }` — lọc bằng `applyExpenseFilter`, sắp theo `spentAt DESC, id DESC`, tổng cộng bằng `BigInt`.
  - `watchBalances(groupId)` → `Map<memberId, MoneyString>`: `computeBalances` trên khoản chi `ACTIVE`/`LOCKED` và thanh toán `COMPLETED`.
  - `watchSummary(groupId)` → tổng chi tiêu, số dư của tôi, thời điểm khoản chi gần nhất, số khoản chi.

### 5.4 Bộ lọc tại máy

Hàm thuần `applyExpenseFilter(items, filter)`, **cùng ngữ nghĩa với `ExpenseSearchService` ở backend**:
- Luôn loại khoản chi `DELETED`.
- Các điều kiện khác nhau kết hợp bằng AND; trong cùng một danh sách (người trả, người chịu, trạng thái) là OR.
- `from`/`to` so với `spentAt`, bao gồm hai đầu.
- Từ khóa: bỏ dấu tiếng Việt và chuyển `đ`/`Đ` → `d`, không phân biệt hoa thường, khớp chuỗi con trong `title` hoặc `description` — tương đương `unaccent(...) ILIKE` ở backend.

### 5.5 Trạng thái mạng

`NetworkStatus` (`online` / `offline`), cung cấp qua một Riverpod provider:
- Nguồn 1: `connectivity_plus` — không có kết nối nào → `offline`; có kết nối lại → thử một request nhẹ để xác nhận.
- Nguồn 2: một interceptor Dio — lỗi `connectionError` / timeout → `offline`; nhận được response (bất kể mã HTTP) → `online`.
- Chuyển `offline → online` kích hoạt các lượt `refresh` ở Mục 5.2.

## 6. Giao diện

- **Thanh ngoại tuyến** gắn qua `builder` của `MaterialApp.router` (hiện ở mọi màn, kể cả màn ngoài shell): "Ngoại tuyến · dữ liệu cập nhật lúc HH:mm" (lấy `lastSyncedAt` mới nhất).
- **Nhãn "Số liệu tạm tính, chưa đồng bộ"** cạnh số dư, tổng chi tiêu và tổng tiền kết quả lọc khi đang ngoại tuyến **hoặc** `lastSyncFailed = true` của nhóm. Khi có mạng và vừa đồng bộ xong thì không hiện nhãn — số trên máy lúc đó chính là số của máy chủ tại mốc `revision` đã lưu.
- **Kho trống:**
  - Có mạng → skeleton như hiện nay tới khi lượt đồng bộ đầu tiên xong.
  - Không có mạng → "Chưa có dữ liệu ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải." — không hiện màn hình lỗi.
- Ô tìm kiếm và bộ lọc ở tab Khoản chi giữ nguyên giao diện, hoạt động cả khi ngoại tuyến.

**Màn hình phải sửa** (đổi provider sang repository, giữ bố cục):
- `my_groups_screen`, `home_screen`: danh sách nhóm và số liệu từng nhóm. Thẻ nhóm ở danh sách nhóm dùng số tự tính khi nhóm đã đồng bộ; trang chủ giữ `myBalance` máy chủ trả kèm `GET /groups` (đã lưu trong kho).
- `group_detail_screen`: chi tiết nhóm, thẻ tổng quan, số dư; `_TransactionsTab` thôi gọi `ExpenseSearchService`, lọc trên Hive, cuộn vô hạn thành phân trang trong bộ nhớ.
- `create_expense_screen`: bộ chọn nhóm và thành viên đọc từ Hive.

Backend `GET /groups/:id/expenses/search` vẫn giữ — G4-2 (xuất bảng kê) dùng lại.

## 7. Kiểm thử

### 7.1 Backend (tích hợp, Postgres thật, theo hạ tầng của `settlements.integration.spec.ts`)

- Tạo / sửa / xóa khoản chi đều làm tăng `revision` của nhóm, và dòng khoản chi mang đúng số vừa cấp.
- Sửa phần chia (`split`) của khoản chi làm tăng `revision` của khoản chi đó.
- Hoàn tất thanh toán khóa N khoản chi → N số phiên bản khác nhau, cộng một số cho chính dòng thanh toán.
- Hai transaction ghi cùng một nhóm chạy đồng thời → số phiên bản cấp đúng thứ tự commit.
- `changes` với `since = 0` trả đủ dữ liệu, gồm cả khoản chi `DELETED`.
- `changes` với `limit` nhỏ → phân trang qua `hasMore`, ghép các trang lại không thiếu không trùng.
- Người ngoài nhóm gọi `changes` → `403`.
- Migration gán số cho dữ liệu có sẵn: mọi dòng có `revision > 0`, không trùng trong cùng nhóm, `groups.revision` bằng số lớn nhất.

### 7.2 Mobile

Bốn ca bắt buộc của plan:
- Tải dữ liệu khi có mạng, tắt mạng, mở lại ứng dụng → vẫn xem được nhóm, khoản chi, số dư.
- Màn hình số dư khi ngoại tuyến có nhãn tạm tính.
- Kho cục bộ trống và không có mạng → trạng thái rỗng có ý nghĩa, không phải màn lỗi.
- Chuyển từ ngoại tuyến sang trực tuyến → dữ liệu tự làm mới.

Thêm:
- `applyExpenseFilter`: kết hợp nhiều điều kiện; OR trong một danh sách; "da lat" khớp "Đà Lạt"; loại `DELETED`.
- `GroupSyncEngine`: phân trang `hasMore`; khoản chi `DELETED` bị xóa khỏi kho; lỗi giữa chừng giữ `revision` của trang cuối đã ghi; hai lần `refresh` đồng thời chỉ gọi API một lượt.
- Đối chiếu: số dư lệch với máy chủ → kho của nhóm bị xóa và tải lại từ `since = 0`.
- Số dư tự tính chỉ cộng thanh toán `COMPLETED`.
- Tab Khoản chi lọc trên Hive khi ngoại tuyến và hiện nhãn tạm tính cạnh tổng tiền.

`HiveLocalStore` được test trên thư mục tạm (`Hive.init(tempDir)`), không mock. Widget test dùng `InMemoryLocalStore` (I/O file thật của Hive không chạy ổn trong vùng fake-async của `testWidgets`); hai cài đặt chạy chung một bộ test hợp đồng để bản giả không lệch bản thật.

**Kiểm thủ công bắt buộc:** chế độ máy bay trên thiết bị Android thật.

## 8. Rủi ro và giới hạn đã biết

- **Sai tiền nếu đồng bộ sót bản ghi.** Đã giảm bằng `revision` theo thứ tự commit và lớp đối chiếu khi mở nhóm. Giữa hai lần mở nhóm thì không đối chiếu.
- **Ghi vào cùng một nhóm phải chờ nhau** ở dòng `groups`. Số lần ghi của một nhóm rất ít nên không đáng kể; nếu sau này có nhóm ghi dồn dập thì đổi sang cách khác (ví dụ bảng nhật ký thay đổi).
- **Thanh toán đổi số dư mà không có dòng khoản chi nào đổi theo** (nhóm không còn khoản `ACTIVE` để khóa). Số dư vẫn đúng vì thanh toán đã có trong Hive, nhưng tab Khoản chi không có dòng giải thích; cần màn lịch sử thanh toán hoặc dòng thanh toán trong tab Nhật ký — ngoài phạm vi.
- **Box của nhóm đã rời không bị dọn** cho tới khi bị mất quyền xem (Mục 5.1). Dung lượng nhỏ nên chấp nhận.
- **Hai đặc tả được nới** (quyết định 7 và 8) đã ghi vào đặc tả gốc (Mục 5, 7.11, 7.14, 13, 14), plan Đợt 2 (G2-10) và `schema.md` (ba cột `revision`, trigger, index).
