# Home hoạt động thật và danh sách "Bạn cần trả" — Thiết kế

**Ngày:** 2026-11-14 · **Làn:** Backend + Mobile · **Nguồn:** trao đổi thiết kế ngày 2026-11-14.

## 1. Phạm vi

Màn Home (`mobile/lib/features/home/presentation/home_screen.dart`) đang gán cứng tên người dùng, thẻ số dư, nhãn "Đã đồng bộ"; thanh tab "Trang chủ / Nhóm của tôi" không làm gì; nút **Thanh toán** có `onTap: () {}`. Thiết kế này:

1. Cho mọi phần của Home hiển thị dữ liệu thật.
2. Thêm màn **Bạn cần trả**: danh sách những người mình đang nợ trên mọi nhóm, có phân trang, mở từ nút Thanh toán.

**Ngoài phạm vi:** bấm ô *Cần nhận* (đã có màn Nhắc nợ theo từng nhóm); trả gộp nhiều người trong một lần; xem danh sách "Bạn cần trả" khi ngoại tuyến; bù trừ nợ giữa các nhóm.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | "Người mình cần trả" = các dòng `fromMemberId = tôi` trong `suggestSettlements` của từng nhóm | Số tiền khớp đúng màn Kế hoạch thanh toán; cùng cách tính với Nhắc nợ cá nhân (spec 2026-11-13), chỉ đảo chiều. Hệ quả chấp nhận được: chỉ hiện người mà thuật toán ghép cho mình trả. |
| 2 | Mỗi cặp (nhóm, người nhận) một dòng, không gộp theo người | Thanh toán vốn đi theo từng nhóm; bấm dòng mở đúng màn Kế hoạch thanh toán của nhóm đó. |
| 3 | Bỏ thanh tab "Trang chủ / Nhóm của tôi" | Trùng với mục Nhóm ở thanh điều hướng dưới và với "Nhóm của bạn · Xem tất cả" ngay trên Home. |
| 4 | Thẻ số dư tính **trên máy** từ `myBalance` của danh sách nhóm | Dữ liệu đã có sẵn và đã lưu trên máy; không cần API mới; ngoại tuyến vẫn hiện. |
| 5 | Phân trang "Bạn cần trả" **ở máy chủ**, kiểu số trang (`PageNumberPaginationQueryDto`, mặc định 20/trang), cắt trong bộ nhớ | Các dòng do thuật toán gợi ý tính ra mỗi lần gọi, không nằm sẵn trong bảng nào nên không `LIMIT/OFFSET` được trong SQL. Số dòng nhỏ: tối đa (số thành viên − 1) mỗi nhóm. Cùng cách với `listDebtors`. |
| 6 | Bấm một dòng → mở màn Kế hoạch thanh toán có sẵn của nhóm đó | Màn này đã có luồng QR, "Đã trả", chặn trùng, xử lý khoản đang chờ. Không viết lại luồng trả tiền. |

## 3. Cách tính số dư trên Home

`myBalance` của mỗi nhóm (backend tính sẵn): dương = nhóm đang nợ mình, âm = mình đang nợ nhóm.

- **Cần nhận** = tổng các `myBalance` dương.
- **Bạn nợ** = tổng trị tuyệt đối các `myBalance` âm.
- **Tổng số dư** = tổng mọi `myBalance` có dấu = Cần nhận − Bạn nợ.

Ví dụ: Đà Lạt +1.000.000, Phòng trọ −300.000, Đi ăn −150.000 → Cần nhận 1.000.000, Bạn nợ 450.000, Tổng +550.000.

Hiển thị tổng: dương màu xanh, âm màu đỏ, bằng 0 màu xám kèm "Đã cân bằng" (giống `_buildGroupBalance` hiện có). Tổng chỉ để tham khảo; tiền giữa các nhóm không bù trừ cho nhau, nên luôn hiện riêng hai ô Cần nhận và Bạn nợ.

**Tính bất biến:** *Bạn nợ* trên Home bằng `totalAmount` của API "Bạn cần trả", vì thuật toán gợi ý cho mỗi người nợ trả đúng bằng số dư âm của họ. Có test khẳng định (Mục 6).

## 4. Backend

### 4.1. `GET /users/me/payables?page=1&limit=20`

- **Chỗ đặt mã:** `BalancesController` + `BalancesService.listMyPayables(userId, page, limit)`. Module `balances` đã có `GroupMemberEntity` repository và hàm `getBalances`; không cần import thêm module.
- **Quyền:** `JwtAuthGuard` (đã gắn ở cấp controller). Không cần guard nhóm vì chỉ đọc nhóm của chính người gọi.
- **Query:** `PageNumberPaginationQueryDto` (`page` ≥ 1, `limit` mặc định 20).

**Các bước:**

1. Lấy các nhóm mình đang tham gia:

   ```sql
   SELECT gm.id AS "myMemberId", gm.group_id AS "groupId", g.name AS "groupName"
     FROM group_members gm
     JOIN groups g ON g.id = gm.group_id
    WHERE gm.user_id = $1 AND gm.left_at IS NULL;
   ```

2. Với mỗi nhóm (song song, `Promise.all`): gọi `getBalances(groupId)` có sẵn (một câu `SUM ... GROUP BY` mỗi nhóm, mỗi thành viên một dòng), rồi `suggestSettlementsMoney(balances)`, giữ các dòng `fromMemberId = myMemberId`, gắn `groupId`, `groupName`.
3. Gộp dòng của mọi nhóm; sắp theo `amount` giảm dần (so sánh BigInt), bằng tiền thì `groupId` tăng dần, rồi `toMemberId` tăng dần — thứ tự cố định giữa các trang.
4. `total` = số dòng; `totalAmount` = tổng `amount` mọi dòng (MoneyString); cắt `[(page − 1) × limit, page × limit)`.
5. Lấy tên và ảnh của người nhận trong trang:

   ```sql
   SELECT gm.id AS "memberId", u.username AS "displayName", u.avatar_url AS "avatarUrl"
     FROM group_members gm
     JOIN users u ON u.id = gm.user_id
    WHERE gm.id = ANY($1::uuid[]);
   ```

**Số truy vấn:** 1 + N + 1 (N = số nhóm). Nhóm đã lưu trữ tự nhiên không có dòng nào vì lưu trữ yêu cầu số dư cả nhóm bằng 0 (`assertAllZero`).

**Phản hồi `200`:**

```json
{
  "items": [
    {
      "groupId": "…",
      "groupName": "Nhóm Đà Lạt",
      "memberId": "…",
      "displayName": "Hà",
      "avatarUrl": null,
      "amount": "200000"
    }
  ],
  "page": 1,
  "limit": 20,
  "total": 5,
  "totalAmount": "450000"
}
```

`memberId` là `group_members.id` của người nhận (khớp `toMemberId` trong gợi ý). DTO đặt trong `balances/dto/balances.dto.ts`, có `@ApiProperty` cho Swagger như các DTO cùng file.

### 4.2. Lỗi

| Tình huống | Phản hồi |
|---|---|
| `page`/`limit` sai kiểu hoặc ngoài khoảng | 400 `BAD_REQUEST` (ValidationPipe) |
| Chưa đăng nhập | 401 (guard hiện có) |
| Không ở nhóm nào / không nợ ai | 200 với `items: []`, `total: 0`, `totalAmount: "0"` |
| `page` vượt quá số trang | 200 với `items: []`, `total` vẫn đúng |

## 5. Mobile

### 5.1. Tầng dữ liệu

Thêm vào `features/balances/data/balances_service.dart` có sẵn: `listMyPayables({int page = 1})` trả về `PayablePage { items, page, limit, total, totalAmount }`, mỗi item `Payable { groupId, groupName, memberId, displayName, avatarUrl, amount }`. Gọi thẳng API, không lưu xuống bộ nhớ cục bộ.

### 5.2. Màn Bạn cần trả (`features/balances/presentation/payables_screen.dart`)

```text
┌─────────────────────────────────────┐
│ ← Bạn cần trả                       │
├─────────────────────────────────────┤
│ Tổng 450.000 ₫ · 5 khoản            │
├─────────────────────────────────────┤
│ (A) Hà                  200.000 ₫ › │
│     Nhóm Đà Lạt                     │
│ (A) Minh                150.000 ₫ › │
│     Phòng trọ                       │
│  ...                                │
├─────────────────────────────────────┤
│        ‹   Trang 1 / 1   ›          │
└─────────────────────────────────────┘
```

- **Lối vào:** route `AppRoute.payables = '/payables'` (GoRoute ngoài shell, như `/notifications`). Mở từ nút **Thanh toán** và từ ô **Bạn nợ** trên Home.
- **Phân trang:** 20 dòng/trang; nút trước/sau; "Trang x / y", `y = max(1, ceil(total / 20))`. Thanh phân trang viết lại theo đúng mẫu ở `debt_reminder_screen.dart` (vài dòng, chưa tách widget chung).
- **Số tiền:** màu đỏ, `formatVndForDisplay`, tôn trọng `amountsHiddenProvider` (che số như phần còn lại của app).
- **Bấm một dòng:** đọc `GroupDetail` từ `groupDetailProvider(groupId)` (cache trên máy). Có thì `push` `SettlementPlanScreen(group: …)`; chưa có (máy chưa từng mở nhóm này) thì `push` `/groups/:id`. Quay lại thì tải lại trang hiện tại.
- **Trạng thái:**
  - đang tải: vòng xoay giữa màn (như màn Nhắc nợ); đổi trang thì thanh tiến trình mảnh phía trên danh sách;
  - không nợ ai (`total = 0`): *"Bạn không nợ ai"*;
  - ngoại tuyến (`connectivityStateProvider`): *"Cần có mạng để xem danh sách"* kèm nút "Thử lại";
  - lỗi tải: `userMessage(e)` kèm nút "Thử lại".

### 5.3. Sửa màn Home

| Phần | Hiện tại | Sau khi sửa |
|---|---|---|
| Đầu trang | Tên "Nguyễn T.Hoài", avatar 🐻 | `userProfileNotifierProvider`: `name` và `avatarUrl` (không có ảnh → chữ cái đầu của tên). Đang tải → shimmer. |
| Thanh tab | "Trang chủ / Nhóm của tôi", không làm gì | Bỏ, cùng `TabController` và `SingleTickerProviderStateMixin`. |
| Thẻ số dư | Số gán cứng | Tính theo Mục 3 từ `myGroupsProvider`. Đang tải hoặc `null` → shimmer. Có nhóm nào `myBalance == null` → cả ba số hiện "—". Ô *Bạn nợ* bấm được → `/payables`. |
| Nhãn đồng bộ | Luôn "Đã đồng bộ" | Theo thứ tự ưu tiên: ngoại tuyến → *Ngoại tuyến* (xám); `needsAction` > 0 → *N cần xử lý* (đỏ); `total` > 0 → *N chờ đồng bộ* (vàng); còn lại → *Đã đồng bộ* (xanh). Nguồn: `connectivityStateProvider`, `outboxSnapshotProvider`. Bấm → `/sync-status`. |
| Nút Thanh toán | `onTap: () {}` | `context.push(AppRoute.payables)`. |

Phần tính ba con số của thẻ số dư tách thành một hàm thuần (`summarizeBalances(List<GroupSummary>)`) để test riêng, không cần dựng widget.

## 6. Kiểm thử

**Unit test backend** (`balances.service.spec.ts`, repository giả):

- chỉ giữ dòng `fromMemberId = tôi`, bỏ dòng mình là người nhận;
- gộp dòng từ nhiều nhóm, gắn đúng `groupId`/`groupName`;
- sắp xếp: tiền giảm dần, bằng tiền thì theo `groupId` rồi `toMemberId`;
- cắt trang đúng; `total`, `totalAmount` tính trên mọi trang; `page` vượt số trang → `items` rỗng;
- không ở nhóm nào → rỗng, `totalAmount: "0"`;
- `totalAmount` = tổng trị tuyệt đối các số dư âm của mình (tính bất biến Mục 3).

**Test tích hợp** (Postgres thật, `npm run test:integration`): hai nhóm có khoản chi thật; người dùng nợ ở cả hai nhóm và là chủ nợ ở một nhóm khác → API trả đúng các dòng mình nợ, không có dòng mình là chủ nợ; thành viên đã rời nhóm không thấy nhóm đó. Test tự xoá dữ liệu của mình ở `afterAll` (không để rác trên DB dùng chung).

**Test mobile:**

- `summarizeBalances`: dương/âm/0, danh sách rỗng, có `null`;
- Home: tên thật ở đầu trang; không còn thanh tab; nhãn đồng bộ theo 4 trạng thái; bấm Thanh toán và ô Bạn nợ mở `/payables`;
- màn Bạn cần trả: hiện dòng và tổng; phân trang trước/sau; trạng thái rỗng, ngoại tuyến, lỗi; bấm dòng có cache → mở `SettlementPlanScreen`, không có cache → mở `/groups/:id`.

**Sửa test cũ:** không có — Home hiện chưa có widget test nào.
