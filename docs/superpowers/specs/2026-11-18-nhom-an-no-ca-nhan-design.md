# Ghi nợ ngoài nhóm bằng nhóm ẩn — thiết kế kiến trúc

**Ngày:** 2026-11-18 · **Trạng thái:** đã duyệt 2026-11-18; chỉnh khi lập kế hoạch (nhóm ẩn không có chủ nhóm, tạo nhóm lúc bấm "Tiếp", bỏ gộp thống kê, API danh sách nợ không phân trang) · **Liên quan:** spec gốc [`2026-09-01-quan-ly-chi-tieu-nhom-design.md`](2026-09-01-quan-ly-chi-tieu-nhom-design.md) (QĐ-2, Mục 6, 7.3, 7.4, 7.15)

## 1. Bài toán

Hiện muốn ghi một khoản chi chung hay một khoản cho mượn thì bắt buộc phải tạo nhóm trước. Với nợ lặt vặt giữa vài người bạn ("cho X mượn 200k", "ăn trưa 300k chia ba với X và Y"), việc tạo và đặt tên nhóm là thừa.

Mục tiêu: thêm tab **"Sổ nợ"**, nơi người dùng chọn một hoặc nhiều người bạn rồi ghi khoản ngay, không cần tạo nhóm. Mọi thứ khác **giống hệt nhóm**: chia tiền 4 kiểu, thanh toán QR, cổng lắng nghe ngân hàng tự xác nhận, nhắc nợ, nhật ký, khóa `LOCKED`, đồng bộ ngoại tuyến.

Những điểm đã chốt với người dùng:

| Câu hỏi | Chốt |
|---|---|
| Loại khoản | Cả khoản cho mượn và khoản chi chia tiền; **một khoản chia được cho nhiều người** |
| Người kia có phải xác nhận không | Không, giống nhóm: ghi là tính ngay, người kia nhận thông báo và sửa được |
| Trả nợ | Đủ như nhóm: QR VietQR, cổng lắng nghe, "Tôi đã chuyển khoản", nhắc nợ |

## 2. Quyết định kiến trúc

**Mỗi tập người tham gia là một nhóm ẩn (`groups.kind = 'HIDDEN'`).** Ghi khoản với {tôi, X} thì dùng nhóm ẩn {tôi, X}. Ghi khoản với {tôi, X, Y} thì dùng nhóm ẩn {tôi, X, Y}. Nhóm ẩn được tạo ở lần ghi đầu tiên và dùng lại ở các lần sau. Về mặt dữ liệu, nó là một nhóm thường, nên mọi bảng tiền (`expenses`, `expense_shares`, `settlements`, `payment_intents`, `ledger_entries`) **không đổi một cột nào**.

Ba phương án đã cân nhắc và loại:

| Phương án | Lý do loại |
|---|---|
| A. `expenses.type` + `group_id` cho phép NULL | Trong hệ thống, "người" trong một khoản chi là thành viên nhóm (`paid_by_member_id`, `expense_shares.group_member_id`, `settlements.payer/payee_member_id`). Bỏ nhóm thì phải thêm cột trỏ tới `user_id` và rẽ hai nhánh ở mọi luồng tiền. Đồng bộ ngoại tuyến cũng không còn chỗ tăng `revision`, vì trigger `bump_group_revision` tăng theo `NEW.group_id`. |
| Một nhóm ảo cố định cho mọi người | Số dư và gợi ý thanh toán trộn giữa người lạ ("A trả D"). `GroupMembershipGuard` cho ai cũng xem được nợ của mọi người. Một thanh toán khóa khoản chi của tất cả (Mục 7.3). Mọi thao tác ghi trên toàn hệ thống tranh khóa cùng một dòng `groups` qua trigger revision. |
| Bảng riêng `friend_debts` | Phải viết lại luồng QR, cổng lắng nghe và nhắc nợ. |

## 3. Mô hình dữ liệu

Migration thêm hai cột vào `groups`, không đụng bảng nào khác:

```sql
ALTER TABLE groups
  ADD COLUMN kind varchar(10) NOT NULL DEFAULT 'GROUP'
    CONSTRAINT "CHK_groups_kind" CHECK (kind IN ('GROUP', 'HIDDEN')),
  ADD COLUMN member_key text;

-- Một tập người chỉ có đúng một nhóm ẩn; hai người bấm cùng lúc vẫn ra một nhóm.
CREATE UNIQUE INDEX "UQ_groups_hidden_member_key" ON groups (member_key) WHERE kind = 'HIDDEN';
ALTER TABLE groups ADD CONSTRAINT "CHK_groups_hidden_key"
  CHECK ((kind = 'HIDDEN') = (member_key IS NOT NULL));
```

- **`member_key`** là các `user_id` của thành viên, **sắp tăng dần, nối bằng dấu phẩy**. Ví dụ `"1b0e…,7c3a…,e91f…"`. Cách chuẩn hóa này giống cặp `user_low_id`/`user_high_id` của `friendships`.
- **`name`** lưu tên các thành viên lúc tạo, nối bằng dấu phẩy và cắt ở 150 ký tự (ví dụ `"An, Bình, Chi"`). Nhờ vậy 12 chỗ đang chèn `group.name` vào thông báo, thống kê và "Bạn cần trả" hiển thị đúng mà không phải sửa. Đổi tên tài khoản sau đó thì tên nhóm ẩn vẫn là tên cũ. Đây là hạn chế đã biết; mobile hiển thị tên lấy trực tiếp từ danh sách thành viên.
- **Tập thành viên cố định suốt đời nhóm**, vì nó chính là khóa `member_key`. Muốn ghi khoản với tập người khác thì dùng (hoặc tạo) một nhóm ẩn khác.
- **Nhóm ẩn không có chủ nhóm: mọi thành viên đều là `MEMBER`.** Ràng buộc `UQ_group_members_single_owner` chỉ cấm *hai* chủ nhóm (unique index một phần trên `group_id` với `role = 'OWNER'`), không bắt buộc phải có một. Nhờ vậy cả 14 route quản trị đã gắn `@RequireRole(OWNER)` tự từ chối nhóm ẩn với 403, không phải sửa từng route (Mục 5).
- **Dòng `group_settings`** vẫn tạo như nhóm thường (chỉ có `join_approval`, không dùng tới) để không phá giả định "mọi nhóm có settings".

Ví dụ các dòng sinh ra khi ghi một khoản:

| Người dùng ghi | `expenses` | `expense_shares` |
|---|---|---|
| "Tôi cho X mượn 200k" | 1: tôi trả 200k | 1: X chịu 200k |
| "Ăn trưa 300k, tôi trả, chia đôi với X" | 1: tôi trả 300k | 2: tôi 150k, X 150k |
| "Ăn tối 600k, X trả, chia ba tôi–X–Y" | 1: X trả 600k | 3: mỗi người 200k |

Khoản cho mượn không cần kiểu chia mới: đó là `EQUAL` với danh sách người chịu chỉ gồm người mượn.

## 4. Luồng ghi khoản mới

```mermaid
sequenceDiagram
    participant M as Mobile (tab Sổ nợ)
    participant H as POST /hidden-groups
    participant E as POST /groups/:id/expenses (sẵn có)
    M->>M: Chọn bạn (1..n), bấm "Tiếp"
    M->>H: { memberUserIds: [X, Y] }
    H->>H: Kiểm người gọi là bạn của từng người<br/>member_key = sort([tôi, X, Y])
    H->>H: INSERT … ON CONFLICT (member_key) DO NOTHING<br/>rồi SELECT theo member_key
    H-->>M: { groupId }
    M->>M: Mở màn thêm khoản chi sẵn có với groupId
    M->>E: Bấm Lưu: tạo khoản chi như nhóm thường (idempotency key sẵn có)
```

**`POST /hidden-groups`** tìm hoặc tạo nhóm ẩn. Endpoint được gọi **khi bấm "Tiếp" sau bước chọn bạn**, vì màn thêm khoản chi cần `groupId` ngay lúc mở để nạp danh sách thành viên: người trả và người chịu đều được chọn theo id thành viên. Nếu người dùng bỏ ngang ở màn thêm khoản chi, nhóm ẩn vẫn còn lại dù rỗng; lần sau chọn đúng tập người đó thì dùng lại nhóm này (Mục 7.3). Quy tắc:

- `memberUserIds` có từ 1 đến 20 người, không chứa người gọi, không trùng nhau.
- **Người gọi phải là bạn bè hiện tại của từng người** trong danh sách. Các thành viên khác không bắt buộc là bạn của nhau, giống nhóm thường.
- Khi tạo mới: một transaction tạo `groups`, các dòng `group_members` (đều là `MEMBER`) và `group_settings`.
- Gọi lại với cùng tập người thì trả về nhóm cũ (idempotent). Hai request chạy song song vẫn chỉ ra một nhóm nhờ `UQ_groups_hidden_member_key`.

Bước tạo khoản chi sau đó **dùng nguyên endpoint của nhóm**, bao gồm idempotency key, kiểm thành viên, nhật ký và thông báo.

**Ngoại tuyến:** nhóm ẩn đã có trên máy thì ghi ngoại tuyến được như nhóm thường. Riêng **khoản đầu tiên với một tập người mới thì cần mạng**, vì phải gọi `POST /hidden-groups` để lấy `groupId`. Khi không có mạng, mobile hiện thông báo lỗi mạng chung của app (`userMessage`), giống mọi thao tác cần máy chủ khác.

## 5. Những chỗ phải đổi ở backend

**Lọc khỏi danh sách nhóm.** Chỉ cần lọc một chỗ: `GroupsService.listMyGroups` lọc `kind = 'GROUP'`, vì mọi nơi liệt kê nhóm của một người đều đi qua hàm này. Thống kê cá nhân theo nhóm (`StatisticsService.getPersonalStatistics`) giữ nguyên: mobile hiện không dùng trường `byGroup`, nên chưa ai cần gộp mục "Ngoài nhóm".

"Bạn cần trả" (`listMyPayables`) **giữ nguyên, không lọc**: nợ ngoài nhóm cũng là nợ cần trả, và tên nhóm ẩn đã là tên các thành viên.

**Chặn thao tác quản trị nhóm.** Vì nhóm ẩn không có `OWNER`, các route sau tự trả 403 qua `@RequireRole(OWNER)` sẵn có:

- sửa nhóm và cấu hình;
- thêm và xóa thành viên;
- lưu trữ và bỏ lưu trữ;
- chuyển quyền chủ nhóm;
- mọi thao tác mời và duyệt yêu cầu vào nhóm. Không tạo được lời mời thì cũng không ai vào nhóm qua link hay QR.

**Chỉ còn `POST /groups/:id/leave` phải chặn riêng**, vì đây là route của thành viên thường. Chặn trong `OwnershipService.leaveGroup`: gặp nhóm ẩn thì trả `GROUP_HIDDEN` (HTTP 409), vì rời nhóm sẽ phá khóa `member_key`.

Gắn nhãn nhóm thì không chặn: nhãn là của riêng từng người, và nhóm ẩn không hiện trong danh sách nhóm, nên vô hại.

**Giữ nguyên, không cần sửa:**
- Tiền: khoản chi (thêm, sửa, xóa, `LOCKED`), thanh toán, QR và cổng lắng nghe.
- Đọc dữ liệu: số dư, gợi ý thanh toán, nhật ký, đồng bộ (theo `groupId`).
- Nhắc nợ: nhắc nợ cá nhân và lịch nhắc nợ định kỳ.

Chi định kỳ và lịch nhắc nợ định kỳ phải do chủ nhóm tạo, nên nhóm ẩn không dùng được hai tính năng này. Đây là phần ngoài phạm vi v1 (Mục 8).

**API mới thứ hai — `GET /hidden-groups/debts`.** Endpoint này không phân trang, vì số bạn của một người có hạn. Nó cung cấp dữ liệu cho màn chính của tab "Sổ nợ". Mỗi dòng là một người bạn có chung ít nhất một nhóm ẩn với mình, kèm **số nợ ròng gộp qua mọi nhóm ẩn có cả hai người** và danh sách các nhóm ẩn đó. Bạn có số nợ bằng 0 vẫn có dòng để xem lại lịch sử; dòng khác 0 xếp trước. Số nợ tính từ **gợi ý thanh toán** (`getSettlementSuggestions`), theo đúng khuôn của `listMyPayables`:
- dòng gợi ý "bạn trả tôi" thì cộng;
- dòng "tôi trả bạn" thì trừ;
- mọi phép tính dùng `BigInt`.

Tính theo gợi ý giúp số trên tab luôn khớp với màn kế hoạch thanh toán của từng nhóm ẩn, và về 0 khi đã trả xong. Cách này tránh được lỗi nợ ảo đã thấy ở Mục 7.15.

**DTO nhóm** thêm trường `kind`, để mobile ẩn các menu quản trị.

## 6. Mobile

- **Tab mới:** "Sổ nợ" trên thanh điều hướng dưới cùng ([main_shell.dart](../../../mobile/lib/core/widgets/main_shell.dart)), thành 5 tab: Trang chủ, Nhóm, Bạn bè, Sổ nợ, Hồ sơ.
- **Màn chính:** danh sách bạn đã từng ghi nợ chung (số nợ bằng 0 thì hiện "Đã cân bằng"), theo dạng "Bạn ấy nợ bạn …" / "Bạn nợ bạn ấy …", lấy từ `GET /hidden-groups/debts`. Nút nổi "Ghi khoản" mở bước chọn bạn.
- **Chọn bạn:** chọn nhiều người từ danh sách bạn bè. Bấm "Tiếp" thì gọi `POST /hidden-groups` để lấy `groupId`, rồi mở **màn thêm khoản chi sẵn có** với `groupId` đó. Danh sách người trong màn tự giới hạn đúng tập đã chọn, vì đó chính là thành viên của nhóm ẩn.
- **Chi tiết một người bạn:** liệt kê các nhóm ẩn có người đó, nhóm hai người lên đầu. Chạm vào một nhóm thì mở **màn chi tiết nhóm sẵn có** ở chế độ ẩn: tiêu đề là tên các thành viên, ẩn nút "Cấu hình nhóm" (nơi chứa rời nhóm, đổi tên, lưu trữ) dựa vào `kind`. Các mục chỉ chủ nhóm mới thấy (duyệt yêu cầu vào nhóm, xóa thành viên) tự ẩn, vì nhóm ẩn không có chủ nhóm.

## 7. Đánh giá số bản ghi tăng theo dữ liệu

### 7.1 Ký hiệu

| Ký hiệu | Ý nghĩa |
|---|---|
| E | Số khoản ghi ngoài nhóm |
| k | Số người trung bình trong một khoản (k ≥ 2) |
| S | Số nhóm ẩn, tức số tập người khác nhau đã từng được chọn ở bước "Tiếp" |
| A | Số lần chọn một tập người **mới** rồi bỏ ngang, không lưu khoản nào |
| P | Số lần thanh toán |

### 7.2 Từng bảng

| Bảng | Số dòng tăng thêm | Bậc tăng |
|---|---|---|
| `expenses` | E | Tuyến tính theo E |
| `expense_shares` | E · k (k nhỏ, là số người trong khoản) | Tuyến tính theo E |
| `settlements`, `payment_intents` | ≈ P | Tuyến tính theo P |
| `ledger_entries` | ≈ số thao tác (tạo, sửa, xóa, trả) | Tuyến tính theo số thao tác |
| **`groups`** (chi phí riêng của nhóm ẩn) | **S** | Tuyến tính, **S ≤ E + A** |
| **`group_members`** (chi phí riêng) | **S · k** | Tuyến tính, ≤ (E + A) · k |
| **`group_settings`** (chi phí riêng) | **S** | Tuyến tính, ≤ E + A |

Ba bảng đầu tăng **giống hệt mọi phương án**, kể cả phương án A. Đó là dữ liệu người dùng tự nhập, không phải chi phí của kiến trúc. Chi phí riêng của nhóm ẩn chỉ là ba dòng cuối: **S · (k + 2)** dòng.

### 7.3 Vì sao không tăng theo cấp số nhân hay bậc hai

Với F người bạn, số tập người *có thể* chọn là 2^F. Nhưng nhóm ẩn **chỉ được tạo khi người dùng chọn đúng tập người đó và bấm "Tiếp"** (Mục 4). Mỗi nhóm ẩn hoặc có ít nhất một khoản, hoặc ứng với một lần bỏ ngang, nên S ≤ E + A. `UQ_groups_hidden_member_key` đảm bảo chọn lại cùng tập người thì dùng lại nhóm cũ, nên bỏ ngang nhiều lần với cùng một tập vẫn chỉ tốn một nhóm. Không bảng nào tăng theo tích của hai đại lượng cùng tăng.

- **Trường hợp xấu nhất:** mỗi khoản dùng một tập người mới, khi đó S = E + A. Chi phí riêng là (E + A) · (k + 2), vẫn tuyến tính và cùng bậc với `expense_shares`.
- **Nhóm rỗng do bỏ ngang (A) không được dọn.** Chỉ khi đo thấy A lớn đáng kể mới cần thêm tác vụ định kỳ xóa các nhóm ẩn không có khoản nào và đã tạo từ lâu.
- **Thực tế:** người ta lặp lại vài nhóm bạn quen thuộc, nên S nhỏ hơn E rất nhiều.

### 7.4 Ước lượng minh họa

Giả định (không phải số đo): 1.000 người dùng, mỗi người ghi 30 khoản ngoài nhóm mỗi tháng, k = 2,5. Mỗi người thuộc khoảng 25 tập người khác nhau trong một năm.

| Sau 1 năm | Số dòng |
|---|---|
| `expenses` | 1.000 × 30 × 12 = **360.000** |
| `expense_shares` | 360.000 × 2,5 = **900.000** |
| Nhóm ẩn S | 1.000 × 25 / 2,5 ≈ **10.000** |
| Chi phí riêng nhóm ẩn: `groups` + `group_members` + `group_settings` | 10.000 × (1 + 2,5 + 1) ≈ **45.000** |

Chi phí riêng ≈ 45.000 / 1.260.000 ≈ **3,6 %** so với dữ liệu khoản chi.

### 7.5 Chi phí truy vấn

- **Theo từng nhóm:** số dư, đồng bộ và danh sách khoản chi đều lọc theo `group_id`, đã có chỉ mục (`IDX_expenses_group_spent_at_id`, `IDX_expenses_group_revision`). Nhóm ẩn thường nhỏ, nên các truy vấn này nhanh hơn nhóm thường.
- **Tranh khóa:** trigger `bump_group_revision` khóa dòng `groups` **của từng nhóm ẩn**, không có điểm tranh khóa chung.
- **Điểm nóng:** `GET /hidden-groups/debts` và "Bạn cần trả" phải có số dư của **mọi nhóm** của người dùng. Cách xử lý đã làm: Mục 7.6.

### 7.6 Số đo thật và hướng mở rộng (2026-11-19)

**Đang chạy (v1):** mỗi lần mở tab, backend tính lại số dư từ dữ liệu gốc: mỗi nhóm một câu, chạy song song (`BalancesService.getBalancesForGroups`), không cache. Thuật toán gợi ý được bỏ qua ở nhóm mà số dư của tôi bằng 0 (Sổ nợ) hoặc không âm ("Bạn cần trả"). Cách này đúng về toán, vì người thuộc phía nào thì chỉ có dòng gợi ý ở phía đó; nó chỉ tiết kiệm CPU, không giảm truy vấn. Số đo của cách này lấy từ `balances.perf.integration.spec.ts`: Postgres Docker cục bộ, nền 1 triệu khoản / 3 triệu phần chia của người khác, trung vị 5 lần, một vòng mạng tới DB ≈ 0,6 ms. DB ở xa thì cộng thêm khoảng ⌈G/10⌉ vòng mạng.

| Một nhóm 3 người có | 100 khoản | 1.000 | 10.000 | 100.000 |
|---|---|---|---|---|
| Thời gian tính số dư | 8,0 ms | 9,8 ms | 27,8 ms | 589,8 ms |

| Một người ở G nhóm (2 người × 50 khoản) | G = 10 | 50 | 200 | 1.000 |
|---|---|---|---|---|
| Số dư mọi nhóm (G câu song song) | 25,8 ms | 62,8 ms | 224,2 ms | 766,8 ms |
| "Bạn cần trả" đầu-cuối | 28,1 ms | 78,1 ms | 217,9 ms | 829,7 ms |

Với quy mô dự kiến (khoảng 25 nhóm ẩn mỗi người, vài chục khoản mỗi nhóm), một lần mở tab tốn dưới 50 ms phía DB. Ngưỡng bắt đầu thấy chậm (khoảng 300 ms) là **khoảng 200–300 nhóm mỗi người** hoặc **một nhóm khoảng 50.000 khoản trở lên**.

**Hướng mở rộng khi lên production và có nhiều người dùng thật** (chưa làm, theo quyết định ngày 2026-11-19): giới hạn thành viên mỗi nhóm, và cache theo revision. Dưới đây là kết quả thử nghiệm để dùng khi đến lúc.

**Gộp thành một câu SQL không dùng được** (thử trên nền 1 triệu khoản, 3 triệu phần chia của người khác). Câu `GROUP BY group_id, member_id` với `ANY(...)` làm planner **quét toàn bảng `expense_shares`**, vì bảng phần chia không có `group_id`. Thời gian vì thế tăng theo dữ liệu của **mọi người**, không theo dữ liệu của tôi: G = 200 mất 917 ms, so với 245 ms nếu chạy từng nhóm. Biến thể `LATERAL` thì chạy lúc nhanh lúc chậm. Bỏ hướng này.

**Cache theo revision: đã thử nghiệm, chưa đưa vào code.** Cách làm khi cần:

1. Một câu theo khóa chính: `SELECT id, revision FROM groups WHERE id = ANY(...)`.
2. Nhóm nào có revision trùng với cache thì dùng luôn số dư đã nhớ, không chạm bảng tiền.
3. Nhóm còn lại chạy câu số dư cũ, trả kèm `(SELECT revision FROM groups WHERE id = $1)` **trong cùng câu lệnh** (cùng ảnh chụp dữ liệu), rồi nhớ lại.
4. Cache là `Map` trong RAM (hoặc Redis nếu chạy nhiều instance), có giới hạn số mục, đầy thì bỏ nhóm lâu không dùng nhất.

Cache không bao giờ trả số cũ: trigger `bump_group_revision` tăng revision ở mọi lần ghi khoản chi hay thanh toán, và sửa phần chia luôn kèm `version + 1` trên dòng khoản chi. **Chỉ dùng cho màn chỉ-đọc**, không dùng trong transaction ghi, vì số dư chưa commit có thể bị nhớ dưới một revision bị rollback.

Số đo của bản thử (Docker, nền 1 triệu khoản / 3 triệu phần chia, nhóm 2 người × 50 khoản). Bản thử đã kiểm số dư từ cache khớp tuyệt đối với số tính trực tiếp:

| G nhóm của tôi | Cũ: từng nhóm | Cache lạnh | Cache ấm | Ấm, 1 nhóm vừa đổi |
|---|---|---|---|---|
| 10 | 16,1 ms | 15,8 ms | 0,7 ms | 8,8 ms |
| 50 | 48,7 ms | 45,4 ms | 1,0 ms | 9,0 ms |
| 200 | 169,1 ms | 166,1 ms | 1,9 ms | 9,6 ms |
| 1.000 | 794,7 ms | 890,6 ms | 49,7 ms | 56,1 ms |
| "Bạn cần trả" đầu-cuối, 1.000 nhóm | — | 906,0 ms | 58,1 ms | — |

Đo lại cách đang chạy: `npm run test:db:up` rồi `DATABASE_URL= PERF=1 npm run test:integration -- balances.perf`.

**Lưu ý cho lúc làm:**

- **Cache lạnh** (lần đầu sau khi khởi động backend) vẫn tốn như cách không cache.
- **Nhóm có khoảng 100.000 khoản** cần ảnh chụp số dư theo mốc; việc này đụng Mục 6.1 nên phải bàn riêng.
- **Giới hạn thành viên:** số đo cho thấy chi phí phụ thuộc vào số nhóm và độ dài lịch sử, không phải số thành viên. Nhóm ẩn đã giới hạn 20 người khác; nhóm thường chưa giới hạn.

### 7.7 Màn bạn bè dùng chung công thức (sửa Mục 7.15 spec gốc, làm 2026-11-19)

Tổng nợ ở màn bạn bè (`GET /friends/debt-summary`, `POST /friends/:userId/remind-debt`) **bỏ cách cộng song phương từng khoản chi** và dùng đúng công thức của tab Sổ nợ: `BalancesService.computeFriendDebts`, chạy trên **mọi nhóm chung** (nhóm thường lẫn nhóm ẩn). Hai màn vì vậy luôn ra cùng một số.

**Lý do:** cách cộng song phương cũ để lại **nợ ảo**. Ví dụ: tôi trả hộ A 100, C trả hộ tôi 100. Gợi ý thanh toán bảo "A trả thẳng C 100". Trả xong thì số dư cả nhóm về 0, nhưng màn bạn bè cũ vẫn hiện "A nợ tôi 100" và "tôi nợ C 100", và còn cho nhắc nợ khoản đó. Test `friend-debt.integration.spec.ts` có ca kiểm đúng tình huống này.

**Đoạn thay thế cho Mục 7.15 spec gốc:**

- **Bỏ** đoạn "Đây không phải là phân rã số dư ròng…", công thức `nợ_song_phương(tôi, X) = Σ…`, và đoạn "Ngoại lệ QT-24". Mọi phép tính tiền quay lại `BigInt` ở tầng service, nên **bỏ phần "Ngoại lệ duy nhất" ở QT-24**.
- **Thay bằng:** `net(tôi, X) = Σ_g [Σ dòng gợi ý "X trả tôi" − Σ dòng gợi ý "tôi trả X"]`, cộng qua mọi nhóm chung g (Mục 6.5). Nhóm lưu trữ có gợi ý rỗng (QT-09) nên chỉ góp mặt trong `sharedGroups`.
- **API giữ nguyên hợp đồng:** phân trang theo `friendId`, bỏ người có số nợ bằng 0, nút "Nhắc nợ" chỉ hiện khi `netAmount > 0`. Thêm trường `remindedToday` để nút nhớ trạng thái "đã nhắc hôm nay" khi mở lại màn.

Đã áp vào spec gốc (Mục 7.15, QĐ-1, phạm vi, QT-24, Phụ lục A) ngày 2026-11-19, sau khi lấy lại phần spec trong stash `tam-truoc-merge`.

## 8. Ngoài phạm vi v1

- Đặt tên tùy ý cho nhóm ẩn, hoặc "nâng" nhóm ẩn thành nhóm thường.
- Chi định kỳ và lịch nhắc nợ định kỳ cho nhóm ẩn (phải do chủ nhóm tạo, mà nhóm ẩn không có chủ nhóm).
- Tạo khoản đầu tiên với một tập người mới khi ngoại tuyến.

## 9. Kiểm thử

- **Tích hợp (Postgres thật):**
  - Gọi `POST /hidden-groups` hai lần, kể cả chạy song song, với cùng tập người thì ra cùng một `groupId`.
  - Thứ tự `memberUserIds` khác nhau vẫn ra cùng nhóm.
  - Chứa người không phải bạn thì bị từ chối 403.
- **Chặn:** rời nhóm ẩn trả `GROUP_HIDDEN`. Nhóm ẩn không có thành viên nào là `OWNER`, nên các route `@RequireRole(OWNER)` tự trả 403. `listMyGroups` không trả nhóm ẩn.
- **Số nợ:**
  - Nhóm ẩn {tôi, X}: X nợ 200k, X trả qua thanh toán `COMPLETED` thì `GET /hidden-groups/debts` về 0.
  - Nhóm ẩn {tôi, X, Y}: kết quả khớp với gợi ý thanh toán của nhóm đó.
- **Mobile:**
  - Tab Sổ nợ hiển thị đúng hai chiều nợ.
  - Luồng chọn bạn → Lưu gọi `POST /hidden-groups` trước rồi mới tạo khoản chi.
  - Chi tiết nhóm ẩn không hiện menu quản trị.

## 10. Quyết định đã chốt khi duyệt

1. Tab tên **"Sổ nợ"**.
2. Hủy kết bạn: nhóm ẩn cũ **vẫn ghi khoản mới được**, giống nhóm thường (thành viên không bắt buộc là bạn của nhau). Điều kiện "phải là bạn bè" chỉ áp dụng lúc **tạo** nhóm ẩn mới.
