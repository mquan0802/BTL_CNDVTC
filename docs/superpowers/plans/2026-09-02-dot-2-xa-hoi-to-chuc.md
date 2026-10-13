# Đợt 2 — Xã hội và tổ chức

**Thời lượng:** Tuần 6 đến tuần 8 · **Khối lượng:** ~46 ngày công · **Số gói:** 13
**Tổng quan và quy ước:** [phan-cong-tong-quan.md](2026-09-02-phan-cong-tong-quan.md)
**Đặc tả nguồn:** [design spec](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) — Mục 7.2, 7.3, 7.9, 7.10, 7.11, 7.12, 7.14

---

## Mục tiêu của đợt

Đợt 1 tạo ra một ứng dụng **đúng**. Đợt 2 làm nó **dùng được thoải mái**: mời người vào nhóm không phải gõ tay id, tìm lại một khoản chi giữa 500 dòng, nhìn thấy tiền đi đâu qua biểu đồ, và tổ chức nhóm theo cách riêng của mỗi người.

Đợt này **không đụng tới lõi tài chính**. Đó là chủ ý: sau khi Đợt 1 đóng, module `expenses`, `balances` và `settlements` bước vào trạng thái ổn định và chỉ được mở ra sửa khi có lỗi. Nhờ vậy Đợt 2 và Đợt 3 chạy trên một nền không rung.

Các gói ở đợt này gần như **độc lập hoàn toàn với nhau** — đây là đợt dễ chia việc nhất, có thể khởi động cả 13 gói cùng lúc nếu đủ người.

### Một gói phải khởi động ngay ngày đầu

**G2-12 (chốt kiến trúc ngoại tuyến)** không tạo ra mã nguồn nào và không thuộc chủ đề của đợt này, nhưng nó nằm ở đây vì Mục 7.14 của đặc tả yêu cầu trả lời câu hỏi xử lý xung đột **trước khi viết dòng mã đầu tiên** của phần ngoại tuyến. Nếu để tới Đợt 3 mới bắt đầu nghiên cứu, làn mobile sẽ mất một tuần nghiên cứu ngay giữa đợt bận nhất.

---

## Làn Backend

### G2-1 · Kết bạn

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-1, G1-2 |
| **Chặn** | G2-2, G2-8 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Quan hệ bạn bè hai chiều có trạng thái chờ chấp nhận, gửi trực tiếp bằng `userId` theo mô hình Facebook: lời mời PENDING **không hết hạn**, tồn tại tới khi được chấp nhận, từ chối, hoặc gỡ.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/friendships/**`

**Giao diện công khai.**

```
GET    /friends/link/:userId                    -> xem trước tài khoản khi mở deep link kết bạn
POST   /friends/requests        { receiverId }  -> tạo lời mời PENDING
GET    /friends                                 -> danh sách bạn đã kết
GET    /friends/requests                        -> lời mời đang chờ mình xử lý (mình là receiver)
POST   /friends/requests/:id/accept
POST   /friends/requests/:id/decline
DELETE /friends/:userId                         -> xóa bạn, im lặng
```

```ts
export class FriendshipsService {
  areFriends(userIdA: string, userIdB: string): Promise<boolean>;
  listFriendIds(userId: string): Promise<string[]>;  // G1-3 dùng để gợi ý thêm vào nhóm
}
```

**Quyết định bỏ cơ chế token mời (cập nhật sau khi lập kế hoạch, trước khi triển khai).** Bản nháp ban đầu của gói này dùng token dùng chung qua link/QR kiểu Locket (`POST /friends/invite-token`, `POST /friends/accept { token }`), quét xong kết bạn ngay không cần bước chấp nhận. Xem lại thấy hai vấn đề: (1) ngay cả Locket cũng không kết bạn ngay khi quét — vẫn tạo ra một lời mời PENDING chờ xác nhận, nên token không né được bước chấp nhận; (2) việc mời người **chưa cài app** qua link công khai là phạm vi của G2-2/G2-8 (đợt sau), không phải của gói kết bạn cơ bản này. Do đó gói này bỏ hẳn token: gửi lời mời trực tiếp bằng `userId` (tìm kiếm tay), lời mời không hết hạn giống Facebook, dùng thẳng bảng `friend_requests` đã có sẵn (`sender_id`, `receiver_id`, `status`), không cần thêm bảng hay cột `expires_at`. Khi G2-2/G2-8 làm luồng quét link cho người đã cài app, chỉ cần resolve link/QR ra `userId` của người kia rồi gọi lại đúng `POST /friends/requests` này — không cần API riêng.

**Hai hành vi phải cài đúng** (Mục 7.2):

1. **Xóa bạn thực hiện im lặng, không thông báo cho người bị xóa.** Và mọi dữ liệu liên quan giữ nguyên: các nhóm chung vẫn hoạt động bình thường, công nợ giữa hai người **không bị ảnh hưởng**, lịch sử không thay đổi. Xóa bạn chỉ gỡ quan hệ trong danh bạ. Đây là điểm dễ cài sai thành xóa dây chuyền.
2. Có lời mời kết bạn thì đẩy thông báo tới người nhận — chưa có hạ tầng hàng đợi (BullMQ) trong repo, nên gói này định nghĩa interface `FriendNotificationDispatcher` + implementation no-op (log), tiêm qua DI token giống pattern `NoopBalanceChecker` ở `groups.module.ts`; worker thật nối vào sau ở G3-3 mà không phải sửa `FriendshipsService`.

**Không thuộc gói này.** Không làm màn hình quét QR (G2-8). Không làm mời vào nhóm (G2-2).

**Kiểm thử bắt buộc.**

- Xóa bạn → nhóm chung vẫn còn cả hai người, số dư giữa hai người **không đổi**
- Xóa bạn → không sinh job thông báo nào
- Tự kết bạn với chính mình → từ chối
- Gửi lời mời khi đã là bạn, hoặc đã có lời mời PENDING (bất kỳ chiều nào) → từ chối, không tạo bản ghi trùng
- Chấp nhận lời mời bởi người không phải `receiver` → từ chối

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G2-2 · Mời vào nhóm bằng QR và deep link (phần máy chủ)

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-3, G2-1 |
| **Chặn** | G2-8 |
| **Ước lượng** | 4 ngày công (tăng từ 2 sau khi thêm luồng duyệt yêu cầu và quản lý mã QR) |

**Mục tiêu.** Hai kênh mời vào nhóm theo Mục 7.2 của đặc tả: **deep link** (gửi yêu cầu, trưởng nhóm duyệt) và **mã QR** (vào thẳng, trưởng nhóm đặt hạn và thu hồi được), dùng chung một cơ chế token.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/groups/invites/**`, migration cho `group_invites` và `group_join_requests` (schema.md Mục 4.19, 4.20).

**Quyết định cập nhật (thay cho bản nháp một token dùng chung).** Bản nháp ban đầu chỉ có một loại token, redeem là vào thẳng. Xem lại thấy deep link là kênh mở — ai cầm được cũng chuyển tiếp được cho người không liên quan — nên tách thành hai loại lời mời có mức kiểm soát khác nhau. Lý do đầy đủ ở Mục 7.2 của đặc tả.

**Giao diện công khai.**

```
# Dùng chung cho cả deep link và QR
GET  /invites/:token                          [công khai]  -> { type, group: { name, avatarUrl, memberCount }, expiresAt }
POST /invites/:token/accept                   [đăng nhập]  -> LINK: { status: 'PENDING', requestId } · QR: { status: 'JOINED', groupId }

# Deep link
GET  /groups/:id/invite-link                  [OWNER]      -> { token, deepLink }   (tự tạo nếu nhóm chưa có link đang dùng)
POST /groups/:id/invite-link/rotate           [OWNER]      -> { token, deepLink, expiresAt }   (link cũ mất hiệu lực ngay; body { expiresAt? }, không truyền = vĩnh viễn)
GET  /groups/:id/join-requests                [OWNER]      -> yêu cầu đang chờ, kèm tên và ảnh người gửi
POST /groups/:id/join-requests/:requestId/approve  [OWNER]
POST /groups/:id/join-requests/:requestId/reject   [OWNER]

# Mã QR
POST /groups/:id/invite-qrs     { expiresAt } [OWNER]      -> { id, token, expiresAt, qrPayload }
GET  /groups/:id/invite-qrs                   [OWNER]      -> mọi mã, kèm trạng thái ACTIVE / EXPIRED / REVOKED
POST /groups/:id/invite-qrs/:inviteId/revoke  [OWNER]
```

**Định dạng deep link.** `group_expense://group-invite/<token>` cho cả hai loại — `type` nằm ở phía máy chủ, không nằm trong URL. `qrPayload` chính là chuỗi deep link đó. Ghi vào `contracts/README.md` để G2-8 làm theo.

**Quy tắc phải cài đúng.**

1. `GET /invites/:token` **không cần đăng nhập** (không gắn `JwtAuthGuard`; codebase không có guard toàn cục nên không cần decorator `@Public()`), và **không trả** `groupId` hay danh sách thành viên. Token sai, hết hạn hoặc đã thu hồi → cùng một lỗi "lời mời không còn hiệu lực", không phân biệt lý do để tránh dò token.
2. `accept` qua `LINK`: từ chối nếu đã là thành viên, đang có yêu cầu `PENDING` với nhóm đó, hoặc nhóm đã lưu trữ. Tạo yêu cầu xong đẩy thông báo cho trưởng nhóm — chưa có hàng đợi, dùng dispatcher no-op như G2-1.
3. `accept` qua `QR`: vào thẳng bằng `GroupsService.addMember` có sẵn (đã chặn nhóm lưu trữ và trùng thành viên). Nếu người này đang có yêu cầu `PENDING` với nhóm đó thì chuyển nó sang `APPROVED`.
4. `approve`: yêu cầu phải đang `PENDING`, nhóm phải ghi được. Nếu người gửi đã trở thành thành viên bằng đường khác trong lúc chờ thì chỉ đánh dấu `APPROVED`, không tạo bản ghi thành viên thứ hai.
5. `expiresAt` của QR bắt buộc, phải ở tương lai và không quá 30 ngày kể từ lúc tạo.

**Không thuộc gói này.** Không cấu hình App Links / Universal Links, không làm màn hình xem trước, không làm luồng "chưa đăng nhập → đăng nhập → quay lại đúng lời mời" (G2-8).

**Kiểm thử bắt buộc.**

- `MEMBER` thường gọi tạo mã QR, tạo lại deep link, duyệt yêu cầu → 403
- `GET /invites/:token` gọi được khi không đăng nhập, không lộ `groupId` và danh sách thành viên
- Mã QR hết hạn hoặc đã thu hồi → `GET` và `accept` đều từ chối
- Deep link cũ sau khi tạo lại → từ chối
- `accept` QR khi đã là thành viên → lỗi rõ ràng, không tạo bản ghi thành viên thứ hai
- `accept` QR hoặc `approve` vào nhóm đã lưu trữ → từ chối
- `accept` LINK hai lần liên tiếp → lần hai bị từ chối, chỉ có một yêu cầu `PENDING`
- `approve` → người gửi thành thành viên; `reject` → không thành thành viên

**Xong khi.**

- [ ] Tám ca kiểm thử trên xanh
- [ ] Định dạng deep link đã ghi vào `contracts/README.md`
- [ ] Đã cập nhật decorator Swagger (`@SwaggerDoc`) cho endpoint mới

---

### G2-3 · Nhãn nhóm

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-3 |
| **Chặn** | G2-9 |
| **Ước lượng** | 3 ngày công |

**Mục tiêu.** Nhãn phân loại nhóm do người dùng tự tạo, có tên, biểu tượng và màu.

**Phạm vi file.** `backend/src/modules/groups/**` (entity và bảng nối nhãn dùng chung với nhóm; API nhãn được đăng ký qua `LabelsModule`).

**Giao diện công khai.**

```
GET    /labels
POST   /labels                    { title, icon?, color? }
PATCH  /labels/:id                { title?, icon?, color? }
DELETE /labels/:id
POST   /groups/:id/labels/:labelId -> gắn nhãn cá nhân vào nhóm
DELETE /groups/:id/labels/:labelId -> gỡ nhãn cá nhân khỏi nhóm
```

**Ràng buộc quan trọng nhất của gói này** (Mục 7.3). Nhãn **thuộc sở hữu riêng của từng người dùng và chỉ người đó nhìn thấy**. Cùng một nhóm có thể được A gắn nhãn "Du lịch" và B gắn nhãn "Bạn cấp 3" mà không ảnh hưởng lẫn nhau. Nghĩa là:

- Mọi truy vấn nhãn phải lọc theo `ownerUserId` của người đang đăng nhập.
- `GET /groups` trả về nhãn **của người gọi**, không phải nhãn của chủ nhóm.
- Không có endpoint nào cho phép xem nhãn của người khác.

Đây là loại lỗi rò rỉ dữ liệu dễ lọt nhất, vì nó không gây lỗi chức năng — chỉ là người dùng thấy nhãn của người khác và không ai để ý cho tới lúc bảo vệ.

**Không thuộc gói này.** Không làm giao diện (G2-9).

**Kiểm thử bắt buộc.**

- A tạo nhãn, B gọi `GET /labels` → không thấy nhãn của A
- A và B cùng gắn nhãn khác nhau cho một nhóm → mỗi người `GET /groups` chỉ thấy nhãn của mình
- A sửa hoặc xóa nhãn của B → 403 hoặc 404
- Xóa nhãn → chỉ gỡ liên kết, nhóm vẫn nguyên vẹn

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh, đặc biệt ca rò rỉ nhãn giữa hai người dùng
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G2-4 · Tìm kiếm và lọc khoản chi

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-4, G1-5 |
| **Chặn** | G2-10, G4-2 (xuất bảng kê dùng đúng bộ lọc này) |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Bộ lọc kết hợp nhiều điều kiện trên danh sách khoản chi, phân trang theo con trỏ, và **tổng số tiền của tập kết quả đang lọc**.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/expenses/search/**`

**Giao diện công khai.**

```
GET /groups/:id/expenses/search
    ?from=&to=                 khoảng thời gian
    &categories=a,b            danh mục
    &paidByMemberIds=x,y       người đã trả
    &sharedByMemberIds=z       thành viên phải chịu
    &statuses=ACTIVE,LOCKED    trạng thái
    &q=                        từ khóa trong mô tả
    &limit=&cursor=

-> { items: Expense[], nextCursor: string | null, totalAmount: MoneyString, totalCount: number }
```

```ts
export interface ExpenseFilter { /* các trường như trên */ }

export class ExpenseSearchService {
  // G4-2 dùng lại để xuất bảng kê theo đúng bộ lọc đang áp dụng
  search(groupId: string, filter: ExpenseFilter, page: PageRequest): Promise<SearchResult>;
  streamAll(groupId: string, filter: ExpenseFilter): AsyncIterable<Expense>;
}
```

**Ba yêu cầu phải cài đúng** (Mục 7.11):

1. **Các điều kiện lọc kết hợp được với nhau.** Không phải chọn một trong các bộ lọc.
2. **Màn hình luôn hiển thị tổng số tiền của tập kết quả đang lọc.** Đặc tả gọi đây chính là thao tác "tổng hợp thủ công" mà đề tài muốn xóa bỏ — nên `totalAmount` không phải tính năng phụ. Nó tính bằng `SUM(amount)` trên toàn bộ tập kết quả, **không phải** tổng của trang hiện tại.
3. **Phân trang theo con trỏ, không theo số trang**, để không bị lặp hoặc sót bản ghi khi có khoản chi mới được thêm trong lúc người dùng đang cuộn.

**Về kiểu tiền trong truy vấn tổng hợp** (Mục 6.6). Vì cột là kiểu số, viết `SUM(amount)` bình thường, không cần ép kiểu. Kết quả `SUM` trở về dưới dạng **chuỗi** như mọi giá trị `decimal` khác, và service xử lý nó bằng `BigInt` y hệt các trường tiền còn lại.

**Con trỏ phải ổn định.** Dùng cặp `(spent_at, id)` chứ không chỉ `spent_at` — hai khoản chi cùng thời điểm sẽ khiến con trỏ chỉ dựa trên thời gian nhảy cóc. Index tương ứng đã được G0-1 tạo sẵn.

**Không thuộc gói này.** Không làm giao diện (G2-10). Không xuất file (G4-2).

**Kiểm thử bắt buộc.**

- Kết hợp bốn bộ lọc cùng lúc → kết quả đúng
- `totalAmount` bằng tổng của **toàn bộ** tập kết quả, không phải tổng trang hiện tại — kiểm bằng cách so với tổng tính lại bằng `BigInt` ở tầng service (ca Tầng 2 của đặc tả)
- Thêm khoản chi mới trong lúc phân trang → không lặp và không sót bản ghi ở trang sau
- Hai khoản chi cùng `spent_at` → con trỏ không nhảy cóc
- Nhóm 500 khoản chi → phản hồi dưới 500ms ở phân vị 95
- Tìm từ khóa tiếng Việt có dấu → khớp đúng

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] `EXPLAIN ANALYZE` cho thấy truy vấn dùng index của G0-1, không quét tuần tự
- [ ] `streamAll` sẵn sàng cho G4-2 dùng lại
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G2-5 · Thống kê

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-4, G1-5 |
| **Chặn** | G2-11 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Các số liệu tổng hợp cho biểu đồ ở G2-11.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/statistics/**`

**Giao diện công khai.**

```
GET /groups/:id/statistics/summary      ?from=&to=
    -> { totalSpent, expenseCount, averagePerExpense, memberCount }

GET /groups/:id/statistics/by-category  ?from=&to=
    -> [{ category, totalAmount, expenseCount, percentage }]

GET /groups/:id/statistics/timeline     ?from=&to=&granularity=day|week|month
    -> [{ period, totalAmount, expenseCount }]

GET /groups/:id/statistics/by-member    ?from=&to=
    -> [{ memberId, user, totalPaid, totalOwed }]

GET /users/me/statistics                ?from=&to=
    -> { totalSpentAcrossGroups, byGroup: [{ groupId, name, totalOwed }] }
```

**Bốn nội dung theo Mục 7.9:** tổng chi tiêu của nhóm theo khoảng thời gian; phân bổ theo danh mục cho biểu đồ tròn; diễn biến theo thời gian cho biểu đồ cột hoặc đường; so sánh mức đóng góp giữa các thành viên. Cộng thêm ở cấp cá nhân: tổng chi tiêu của bản thân trên tất cả các nhóm.

**Hai điểm dễ sai:**

1. **Mọi giá trị trả về là chuỗi tiền, kể cả kết quả `SUM`.** `percentage` thì là số thực bình thường vì nó không phải tiền.
2. **Khoản chi đã xóa mềm không được tính.** Dễ quên vì truy vấn thống kê thường viết mới chứ không tái dùng repository của G1-4.

**Không thuộc gói này.** Không vẽ biểu đồ (G2-11). Không xuất file (G4-2).

**Kiểm thử bắt buộc.**

- Tổng theo danh mục cộng lại bằng đúng tổng chi tiêu của nhóm
- Khoản chi đã xóa mềm không xuất hiện trong bất kỳ thống kê nào
- Khoảng thời gian rỗng → trả mảng rỗng, không lỗi
- `granularity=month` gom đúng theo múi giờ Việt Nam, không theo UTC
- Thống kê cá nhân xuyên nhóm chỉ tính các nhóm người đó là thành viên
- Kết quả khớp với tổng tính lại bằng `BigInt` ở tầng service (ca Tầng 2 của đặc tả)

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Mọi trường tiền trả ra là chuỗi
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G2-6 · Chuyển quyền chủ nhóm và rời nhóm

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-3, G1-5 |
| **Chặn** | Không |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Gỡ ngõ cụt được mô tả ở Mục 7.12 của đặc tả: chủ nhóm đã cân bằng công nợ và muốn rời đi sẽ khiến nhóm mất chủ vĩnh viễn — không ai mời được thành viên mới, không ai tạo được chi tiêu định kỳ, không ai lưu trữ được nhóm.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/groups/ownership/**`

**Giao diện công khai.**

```
POST /groups/:id/transfer-ownership   { toMemberId }   [OWNER]
POST /groups/:id/leave
```

**Quy tắc phải thực thi.** QT-07, QT-20.

**Bốn quy tắc cài đúng theo Mục 7.12:**

1. Chủ nhóm chuyển quyền cho một thành viên **đang hoạt động** khác bất kỳ lúc nào. Sau khi chuyển, người cũ trở thành `MEMBER` thường.
2. Chủ nhóm **không được rời nhóm khi chưa chuyển quyền**, kể cả khi số dư đã bằng 0 (QT-20).
3. Nhóm chỉ có một thành viên duy nhất, chính là chủ nhóm, thì được rời và **nhóm tự chuyển sang trạng thái lưu trữ**.
4. Mọi lần chuyển quyền đều ghi vào nhật ký nhóm và thông báo cho cả nhóm.

Cộng thêm QT-07: không thể rời nhóm khi số dư của mình khác 0 — gọi `assertMemberZero` của G1-5.

**Không thuộc gói này.** Không làm giao diện (thuộc G1-10, bổ sung sau).

**Kiểm thử bắt buộc.**

- Chủ nhóm rời nhóm khi chưa chuyển quyền → bị từ chối (ca Tầng 2 của đặc tả)
- Rời nhóm khi số dư khác 0 → bị từ chối
- Chuyển quyền cho người đã rời nhóm → bị từ chối
- Chuyển quyền cho chính mình → bị từ chối
- Nhóm một thành viên: chủ nhóm rời → nhóm chuyển sang lưu trữ, không bị mắc kẹt
- Sau khi chuyển quyền, người cũ gọi endpoint cần `OWNER` → 403

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Mọi lần chuyển quyền sinh `LEDGER_ENTRY` và job thông báo cho cả nhóm
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G2-7 · Trang quản trị hệ thống — **cắt được, ưu tiên cắt số 1**

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-1, G1-3 |
| **Chặn** | Không |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Trang web nội bộ **chỉ-đọc với dữ liệu tài chính**, dùng để trình bày phần vận hành trong báo cáo.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/admin/**` và `backend/admin-web/**` (trang tĩnh đơn giản, không cần framework nặng)

**Giao diện công khai.**

```
GET  /admin/users              ?q=&limit=&cursor=
GET  /admin/groups             ?q=&limit=&cursor=
POST /admin/users/:id/lock       -> khóa tài khoản, gọi revokeAllTokensForUser của G1-1
POST /admin/users/:id/unlock
GET  /admin/logs               ?level=&from=&to=
GET  /admin/queues                                -> độ dài hàng đợi và số job thất bại (G3-3 lấp)
```

**Ràng buộc tuyệt đối** (Mục 3 và 7.10). Quản trị viên **không có quyền sửa dữ liệu tài chính của bất kỳ nhóm nào**. Không sửa khoản chi, không sửa số dư, không xóa nhật ký. Đặc tả nói rõ lý do: nếu quản trị viên sửa được số tiền thì nguyên tắc sổ bất biến ở Mục 6 mất hiệu lực.

Việc duy nhất quản trị viên **ghi** được là khóa và mở khóa tài khoản vi phạm.

**Không thuộc gói này.** Không làm trang quản trị đẹp. Đây là trang nội bộ, bảng HTML là đủ.

**Đã triển khai trước một lát cắt nhỏ (xem thiết kế đầy đủ ở Mục 7.2 và 7.10 của đặc tả; plan chi tiết: [2026-09-26-cau-hinh-kenh-chia-se.md](2026-09-26-cau-hinh-kenh-chia-se.md)).** Trước khi gói này được làm trọn vẹn, phần cấu hình kênh chia sẻ liên kết kết bạn đã dùng luôn `backend/src/modules/admin/**` làm nơi đặt `AdminGuard` và các endpoint `GET/POST/PATCH /admin/share-channels`, vì đây là chức năng nhỏ, không đụng dữ liệu tài chính, phù hợp bootstrap khung admin trước. Kênh chia sẻ cấu hình động (admin tạo/sửa kênh, không cần phát hành lại ứng dụng). Giao diện quản trị của lát cắt này nằm **trong ứng dụng di động** (mục "Quản trị" ở màn Hồ sơ, chỉ hiện khi `GET /users/me` trả `isAdmin = true`), **chưa làm** `backend/admin-web/**`. Xác thực admin hiện tạm bằng danh sách email trong biến môi trường `ADMIN_EMAILS` — cần thay bằng `role` trong `users` khi gói này được làm đầy đủ với `admin/users`, `admin/groups`. Màn quản trị có sẵn hai khối **"Cấu hình hệ thống"** và **"Đẩy thông báo"** ở dạng placeholder "đang phát triển", chưa có chức năng.

**Kiểm thử bắt buộc.**

- Không tồn tại endpoint `admin` nào ghi vào **bảng tài chính** — kiểm bằng cách liệt kê toàn bộ route của module và khẳng định chỉ có hai route ghi vào dữ liệu tài chính/tài khoản là lock và unlock (`POST` và `PATCH /admin/share-channels` được phép ghi vì `share_channels` không phải dữ liệu tài chính)
- Người dùng thường gọi endpoint admin → 403
- Khóa tài khoản → refresh token của người đó bị thu hồi ngay, họ không dùng tiếp được
- Nhật ký nhóm không có endpoint xóa nào trong module admin

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Danh sách route của module admin đã được rà và ghi vào mã kèm chú thích
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

## Làn Mobile

### G2-8 · Kết bạn, mã QR và deep link

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-9, G2-1, G2-2 |
| **Chặn** | Không |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Luồng mời mượt từ đầu tới cuối. Đặc tả nhấn mạnh ở Mục 7.2: vì mọi thành viên bắt buộc phải có tài khoản (QĐ-4), **luồng mời cần được đầu tư kỹ** và đây là **hạng mục bắt buộc của Đợt 2, không phải tùy chọn**.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/friends/**`, cộng cấu hình nền tảng trong `mobile/android/` và `mobile/ios/`

**Nội dung.**

- Danh sách bạn bè, danh sách lời mời đang chờ.
- Sinh mã QR của mình và của nhóm; màn hình quét QR bằng camera.
- Chia sẻ liên kết mời qua ứng dụng nhắn tin.
- **Deep link đầy đủ:** liên kết mời (`group_expense://group-invite/<token>`, dùng chung cho deep link và QR) đưa người **chưa cài ứng dụng** tới cửa hàng ứng dụng, và sau khi cài và đăng nhập lần đầu thì **mở lại đúng lời mời đó** — vào thẳng nhóm nếu là QR, gửi yêu cầu vào nhóm nếu là deep link. Đây là yêu cầu đặt tên rõ trong đặc tả, không được rút gọn thành "mở app nếu đã cài".
- **Màn xem trước lời mời** gọi `GET /invites/:token` (không cần đăng nhập), hiện nút "Vào nhóm" (QR) hoặc "Gửi yêu cầu vào nhóm" (deep link) theo `type`. Bấm nút khi chưa đăng nhập → màn đăng nhập → đăng nhập xong quay lại đúng lời mời và gọi `POST /invites/:token/accept`.
- **Quản lý lời mời cho trưởng nhóm:** tạo/thu hồi mã QR có đặt hạn, tạo lại deep link, danh sách yêu cầu vào nhóm với nút duyệt / từ chối.
- Xóa bạn: hộp thoại xác nhận có ghi rõ "công nợ và các nhóm chung không bị ảnh hưởng", để người dùng không sợ mất dữ liệu.

**Phần khó nhất là chuỗi cài đặt trễ.** Cần: cấu hình Android App Links (`assetlinks.json`) và iOS Universal Links (`apple-app-site-association`), một trang web đích để chuyển hướng tới cửa hàng, và lưu token mời qua chuỗi cài đặt. Nếu không dựng được hạ tầng web, dùng dịch vụ deferred deep link — chọn phương án nào cũng được nhưng phải **thử thật trên thiết bị chưa cài ứng dụng**.

**Không thuộc gói này.** Không làm phần máy chủ của token mời (G2-1, G2-2).

**Kiểm thử bắt buộc.**

- Widget test cho màn hình danh sách bạn bè ở ba trạng thái
- Test phân tích deep link: từ URL ra đúng loại lời mời và token
- **Kiểm thủ công bắt buộc, ghi lại kết quả:** gỡ ứng dụng khỏi thiết bị thật, quét mã QR mời, cài đặt, đăng nhập lần đầu, xác nhận vào đúng nhóm; làm lại với deep link, xác nhận yêu cầu vào nhóm đã được gửi tới trưởng nhóm

**Xong khi.**

- [ ] Hai ca kiểm thử tự động xanh
- [ ] Chuỗi cài đặt trễ đã thử thành công trên thiết bị Android thật và ghi lại bằng ảnh chụp màn hình
- [ ] Quét QR chạy được trên thiết bị thật với camera thật

---

### G2-9 · Nhãn nhóm (giao diện)

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-10, G2-3 |
| **Chặn** | Không |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Tạo, sửa, xóa nhãn và lọc danh sách nhóm theo nhãn.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/labels/**`

**Nội dung.** Màn hình quản lý nhãn có bộ chọn biểu tượng và bộ chọn màu; gán nhãn cho nhóm từ màn hình chi tiết nhóm; dải chip lọc theo nhãn ở đầu danh sách nhóm.

**Một dòng chữ cần có trong giao diện.** Ở màn hình quản lý nhãn, ghi rõ "nhãn chỉ mình bạn nhìn thấy". Không có dòng này, người dùng sẽ tưởng mình đang đặt tên cho cả nhóm.

**Kiểm thử bắt buộc.** Widget test cho việc lọc danh sách nhóm theo nhãn, và cho trạng thái chưa có nhãn nào.

**Xong khi.**

- [ ] Hai ca kiểm thử trên xanh
- [ ] Chạy được trên backend thật

---

### G2-10 · Tìm kiếm và lọc khoản chi (giao diện)

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-11, G2-4 |
| **Chặn** | G4-4 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Giao diện bộ lọc kết hợp nhiều điều kiện, và hiển thị nổi bật tổng số tiền của tập kết quả.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/search/**`

**Nội dung.**

- Ô tìm kiếm theo mô tả, có giảm tần suất gọi API khi gõ.
- Bảng lọc dạng bottom sheet: khoảng thời gian, danh mục nhiều lựa chọn, người đã trả, thành viên phải chịu, trạng thái.
- **Tổng số tiền của tập kết quả hiển thị cố định ở đầu danh sách**, luôn nhìn thấy khi cuộn. Đây là giá trị chính của màn hình, không phải một dòng phụ ở cuối.
- Dải chip cho biết đang áp bộ lọc nào, mỗi chip có nút gỡ; nút xóa toàn bộ bộ lọc.
- Cuộn vô hạn theo con trỏ.
- Trạng thái "không tìm thấy khoản chi nào khớp" phân biệt rõ với trạng thái "nhóm chưa có khoản chi nào".

**Cập nhật sau khi triển khai.** Thanh tìm kiếm và bộ lọc nằm thẳng trong tab Khoản chi của màn chi tiết nhóm, không tách màn riêng. Bộ lọc danh mục tạm bỏ vì chưa có API liệt kê danh mục của nhóm.

**Thay đổi do G3-6 (`2026-10-04-g3-6-offline-read-design.md`, quyết định 8 và 9).** Khi G3-6 hoàn thành, tab Khoản chi chuyển sang lọc trên kho cục bộ (Hive) để dùng được cả khi ngoại tuyến, và **tổng tiền được cộng tại máy bằng `BigInt`** trên đúng tập đang hiển thị — thay cho quy định "không tự cộng ở client" bên dưới. Quy định cũ viết khi danh sách còn đến từ server theo từng trang, nên cộng ở client sẽ ra tổng của trang hiện tại; nay danh sách và tổng cùng một nguồn đầy đủ nên luôn khớp. Hai dòng có đánh dấu bên dưới chỉ còn đúng cho tới khi G3-6 xong.

**Kiểm thử bắt buộc.**

- Widget test: áp ba bộ lọc rồi gỡ từng cái, danh sách cập nhật đúng
- Tổng số tiền hiển thị đúng giá trị server trả về, không tự cộng ở client *(thay bằng ca của G3-6: tổng tại máy khớp tổng tính lại bằng `BigInt` trên tập đã lọc)*
- Trạng thái không có kết quả khác trạng thái rỗng ban đầu

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Chạy mượt trên thiết bị thật với nhóm 500 khoản chi
- [ ] Tổng tiền lấy từ `totalAmount` của server, không tính lại ở client *(hết hiệu lực khi G3-6 xong, xem ghi chú trên)*

---

### G2-11 · Thống kê và biểu đồ

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-10, G2-5 |
| **Chặn** | Không |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Màn hình thống kê nhóm và thống kê cá nhân, với bốn loại biểu đồ.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/statistics/**`

**Nội dung.**

- Bộ chọn khoảng thời gian, có các lựa chọn nhanh: tháng này, tháng trước, 3 tháng, toàn bộ.
- Thẻ tổng quan: tổng chi tiêu, số khoản chi, trung bình mỗi khoản.
- **Biểu đồ tròn** phân bổ theo danh mục.
- **Biểu đồ cột hoặc đường** diễn biến theo thời gian, đổi được mức gom theo ngày, tuần, tháng.
- **Biểu đồ cột ngang** so sánh mức đóng góp giữa các thành viên.
- Màn hình thống kê cá nhân: tổng chi tiêu của bản thân trên tất cả các nhóm.

**Yêu cầu về hiển thị tiền trên biểu đồ.** Nhãn trục và chú giải dùng `formatVndForDisplay` của G0-5. Thư viện biểu đồ cần `double` để vẽ — **được phép chuyển sang `double` chỉ để vẽ**, nhưng mọi con số hiển thị dạng chữ phải lấy từ chuỗi gốc. Ghi một chú thích ngay tại chỗ chuyển đổi giải thích điều này, vì người đọc mã sau sẽ tưởng đây là vi phạm QĐ-7.

**Kiểm thử bắt buộc.**

- Widget test: mỗi biểu đồ dựng được với dữ liệu mẫu và với dữ liệu rỗng
- Nhãn tiền trên biểu đồ khớp chuỗi gốc từ API, không bị sai số làm tròn
- Đổi khoảng thời gian → biểu đồ cập nhật

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Bốn loại biểu đồ đều vẽ được trên thiết bị thật
- [ ] Chỗ chuyển sang `double` có chú thích giải thích

---

## Làn Tài liệu và Kiểm thử

### G2-12 · Chốt kiến trúc hoạt động ngoại tuyến

| | |
|---|---|
| **Làn** | Tài liệu (nghiên cứu) |
| **Phụ thuộc** | G1-11 (cần hiểu luồng tạo khoản chi thực tế) |
| **Chặn** | **G3-6, G3-7, G3-8 — toàn bộ nhánh ngoại tuyến của Đợt 3** |
| **Ước lượng** | 3 ngày công |
| **Khởi động** | **Ngày đầu tiên của Đợt 2**, không để muộn hơn |

**Mục tiêu.** Trả lời ba câu hỏi mở ở Mục 7.14 của đặc tả và cập nhật kết quả vào tài liệu. Đặc tả ghi rõ: câu hỏi thứ ba là câu khó nhất và **cần được trả lời trước khi viết dòng mã đầu tiên** của phần này.

**Phạm vi file (sở hữu độc quyền).** `docs/superpowers/specs/adr-001-kien-truc-ngoai-tuyen.md`

**Ba câu hỏi phải trả lời, mỗi câu một mục có lý do và đánh đổi:**

1. **Lưu trữ cục bộ bằng gì** — SQLite qua `drift` hoặc `sqflite`, hay `hive`, hay giải pháp khác. Tiêu chí đánh giá nên gồm: có truy vấn được theo nhiều điều kiện không (vì G2-10 cần lọc cả khi ngoại tuyến), có migration không, và độ nặng khi thêm vào dự án.
2. **Mô hình đồng bộ** — hàng đợi thao tác chờ gửi lại theo thứ tự, hay đồng bộ theo mốc thời gian thay đổi. Lưu ý QT-23 yêu cầu mọi thao tác chờ gửi phải có khóa chống trùng, và QT-22 cấm tạo thanh toán khi ngoại tuyến.
3. **Xử lý xung đột** — khi thao tác ngoại tuyến đụng phải dữ liệu đã đổi trên máy chủ, hệ thống báo cho người dùng thế nào và giải quyết ra sao.

**Ba tình huống xung đột cụ thể phải có câu trả lời bằng chữ trong tài liệu:**

- Khoản chi tạo lúc ngoại tuyến, nhưng khi lên mạng thì nhóm **đã có thanh toán hoàn tất** trong lúc đó. Khoản chi mới vẫn tạo được (nó ở sau mốc thanh toán nên vẫn `ACTIVE`) hay bị từ chối?
- Sửa khoản chi lúc ngoại tuyến, nhưng khoản chi đó **đã bị khóa** trên máy chủ (QT-05). Báo cho người dùng thế nào? Có tự chuyển thành khoản chi điều chỉnh không, hay bắt người dùng quyết định?
- Sửa khoản chi lúc ngoại tuyến, nhưng **số phiên bản đã đổi** vì người khác sửa trước (QT-19). Hiện gì cho người dùng?

Tài liệu cũng phải nêu rõ nguyên tắc bất di bất dịch của Mục 7.14: số dư hiển thị lúc ngoại tuyến là **giá trị tạm tính tại thiết bị**, giao diện phải nói rõ điều đó, và **máy chủ vẫn là nguồn sự thật duy nhất**.

**Đầu ra kèm theo.** Một bản phác cấu trúc bảng cục bộ và cấu trúc hàng đợi thao tác, đủ chi tiết để G3-6 và G3-7 code theo mà không phải thiết kế lại.

**Xong khi.**

- [ ] Ba câu hỏi đều có câu trả lời kèm lý do và đánh đổi, không phải chỉ nêu lựa chọn
- [ ] Ba tình huống xung đột đều có cách xử lý cụ thể, gồm cả thông điệp hiển thị cho người dùng
- [ ] Có bản phác cấu trúc lưu trữ cục bộ
- [ ] Đã trình bày cho cả nhóm và được thống nhất — vì quyết định này ảnh hưởng tới cả backend (khóa chống trùng ở phía API)

---

### G2-13 · Kiểm thử hồi quy và hợp đồng

| | |
|---|---|
| **Làn** | Kiểm thử |
| **Phụ thuộc** | Các gói của Đợt 2 |
| **Chặn** | Cổng nghiệm thu Đợt 2 |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Bảo đảm Đợt 2 không làm vỡ lõi tài chính của Đợt 1, và hợp đồng API vẫn khớp thực tế.

**Phạm vi file (sở hữu độc quyền).** `backend/test/regression/**`

**Nội dung.**

- Chạy lại toàn bộ bộ kiểm thử của G1-8 sau khi Đợt 2 merge xong, xác nhận không có ca nào đỏ.
- Ca rò rỉ dữ liệu giữa người dùng: A không thấy nhãn của B, A không thấy nhóm của B, A không thấy thống kê của B, `GET /users/:id` không lộ email và số tài khoản.
- Kiểm hiệu năng: dựng nhóm 20 thành viên và 500 khoản chi bằng seed, đo `GET /groups/:id/balances`, `GET /groups/:id/expenses/search` và `GET /groups/:id/statistics/by-category`, ghi lại phân vị 95.

**Xong khi.**

- [ ] Bộ kiểm thử của G1-8 vẫn xanh nguyên vẹn
- [ ] Bốn ca rò rỉ dữ liệu đều xanh
- [ ] Kiểm thử hợp đồng xanh
- [ ] Số đo hiệu năng đã ghi vào `docs/superpowers/specs/performance-baseline.md` — đây là số liệu sẽ dùng lại trong báo cáo ở Đợt 4

---

## Cổng nghiệm thu Đợt 2

- [ ] Toàn bộ kiểm thử Tầng 1 và Tầng 2 của Đợt 1 và Đợt 2 **xanh trên CI**
- [ ] Ứng dụng chạy được trên **thiết bị Android thật**
- [ ] Chuỗi deep link cài-đặt-trễ đã thử thành công trên thiết bị chưa cài ứng dụng
- [ ] Ba yêu cầu hiệu năng đo được và ghi lại: số dư, tìm kiếm, thống kê đều dưới 500ms ở phân vị 95 với nhóm 20 thành viên và 500 khoản chi
- [ ] **Tài liệu quyết định kiến trúc ngoại tuyến đã được cả nhóm thông qua** — nếu chưa, Đợt 3 không mở phần ngoại tuyến
- [ ] Không có rò rỉ dữ liệu giữa người dùng: nhãn, nhóm, thống kê, hồ sơ
- [ ] Dữ liệu seed đủ để demo cả tìm kiếm lẫn thống kê mà không phải nhập tay
