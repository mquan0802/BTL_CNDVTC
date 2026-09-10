# Đợt 1 — Xương sống công nợ

**Thời lượng:** Tuần 2 đến tuần 5 · **Khối lượng:** ~68 ngày công · **Số gói:** 14
**Tổng quan và quy ước:** [phan-cong-tong-quan.md](2026-09-02-phan-cong-tong-quan.md)
**Đặc tả nguồn:** [design spec](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) — Mục 6, 7.1, 7.4, 7.5, 7.8, 9.1, 10

---

## Mục tiêu của đợt

Kết thúc Đợt 1, ứng dụng đã **dùng được thật**: đăng nhập, tạo nhóm, mời người, ghi khoản chi với đủ 4 kiểu chia, xem số dư, xem gợi ý thanh toán tối ưu, ghi nhận trả tiền thủ công, và xem nhật ký nhóm.

Đây là đợt quan trọng nhất. Nếu chỉ làm được Đợt 1 mà không kịp Đợt 2 và 3 thì đồ án vẫn là một sản phẩm hoàn chỉnh — đặc tả đã ghi rõ điều này ở Mục 14.

**Bình luận, phản đối và khóa lạc quan nằm ở đợt này, không dời sang sau.** Chúng thay đổi mô hình khoản chi (thêm trạng thái `DISPUTED`, thêm cột số phiên bản) nên phải có mặt từ đầu. Ghép vào sau nghĩa là viết lại module khoản chi.

### Đường găng

`G1-3` → `G1-4` → `G1-6` → `G1-7` là chuỗi phụ thuộc dài nhất, khoảng 22 ngày công liên tiếp cho một người. Đây là lý do Mục 5 của tài liệu tổng quan đề nghị gộp G1-4, G1-5, G1-6, G1-7 cho **một người vững nhất**, và người đó không nhận thêm gói nào khác trong đợt này.

Các gói khác chạy song song quanh đường găng: G1-1 và G1-2 độc lập; toàn bộ làn mobile chạy trên mock server và chỉ chuyển sang backend thật khi từng endpoint sẵn sàng.

---

## Làn Backend

### G1-1 · Xác thực và phiên đăng nhập

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-1, G0-3, G0-4 |
| **Chặn** | G1-10, và gián tiếp mọi endpoint cần đăng nhập |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Đăng nhập bằng Google Sign-In, cấp access token 15 phút và refresh token 7 ngày có xoay vòng và thu hồi được, cộng một đường đăng nhập demo bằng email và mật khẩu cho buổi bảo vệ.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/auth/**`

**Giao diện công khai.**

```
POST /auth/google        { idToken }              -> { accessToken, refreshToken, user }
POST /auth/demo-login    { email, password }      -> { accessToken, refreshToken, user }
POST /auth/refresh       { refreshToken }         -> { accessToken, refreshToken }
POST /auth/logout        { refreshToken }         -> 204
POST /auth/logout-all                             -> 204
```

```ts
// Module khác dùng service này, không tự giải mã token
export class AuthService {
  verifyAccessToken(token: string): Promise<AuthenticatedUser>;
  revokeAllTokensForUser(userId: string): Promise<void>; // dùng khi admin khóa tài khoản (G2-7)
}
```

**Quy tắc phải thực thi.** QT-14 — đăng xuất phải thu hồi refresh token **phía máy chủ**, không chỉ xóa trên thiết bị.

**Ba yêu cầu cụ thể về refresh token** (Mục 7.1):

- **Xoay vòng:** mỗi lần dùng refresh token để lấy access token mới, token cũ bị vô hiệu ngay và cấp token mới. Dùng lại token cũ phải bị từ chối.
- **Thu hồi khi đăng xuất:** xóa khỏi Redis hoặc đánh dấu đã thu hồi. Thiếu bước này thì nút đăng xuất chỉ có tác dụng hình thức còn token vẫn sống đủ 7 ngày.
- **Đăng xuất mọi thiết bị:** thu hồi toàn bộ refresh token của người dùng, dùng chung cơ chế trên.

**Về đường đăng nhập demo.** Chỉ hoạt động với các tài khoản đã seed sẵn ở G0-6, và **chỉ bật khi biến môi trường `DEMO_LOGIN_ENABLED=true`**. Mục đích theo Mục 14 của đặc tả: giảng viên tự thử được, và buổi bảo vệ không phụ thuộc việc mạng có truy cập được Google hay không. Mật khẩu vẫn phải băm bằng `argon2` hoặc `bcrypt` — đây là đường lui demo, không phải cái cớ để lưu mật khẩu thô.

**Không thuộc gói này.** Không làm màn hình đăng nhập (G1-10). Không làm kết bạn (G2-1). Không khóa tài khoản (G2-7, gói đó gọi `revokeAllTokensForUser`).

**Kiểm thử bắt buộc.**

- Đăng xuất rồi dùng lại refresh token cũ → bị từ chối (ca Tầng 2 của đặc tả)
- Xoay vòng: dùng refresh token một lần rồi dùng lại chính nó → bị từ chối
- Access token hết hạn → trả 401 với `error.code` đúng để client biết cần refresh
- `logout-all` rồi dùng refresh token từ thiết bị thứ hai → bị từ chối
- Đăng nhập demo khi `DEMO_LOGIN_ENABLED=false` → trả 404, không trả 401 (không tiết lộ đường này tồn tại)
- Log của request đăng nhập **không chứa** chuỗi token nào

**Xong khi.**

- [ ] Cả 6 ca kiểm thử trên xanh
- [ ] Refresh token lưu ở Redis với TTL 7 ngày, không lưu token thô mà lưu băm của nó
- [ ] 6 tài khoản seed đăng nhập demo được
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-2 · Người dùng và hồ sơ

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-1, G0-4 |
| **Chặn** | G1-3, G2-1, G3-10 (cần thông tin tài khoản nhận tiền để sinh VietQR) |
| **Ước lượng** | 3 ngày công |

**Mục tiêu.** Quản lý hồ sơ người dùng và thông tin tài khoản nhận tiền — thứ mà Đợt 3 cần để sinh mã QR thanh toán.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/users/**`

**Giao diện công khai.**

```
GET   /users/me                          -> hồ sơ đầy đủ của chính mình
PATCH /users/me       { displayName?, avatarUrl? }
GET   /users/:id                         -> hồ sơ công khai (tên, ảnh) của người khác
PUT   /users/me/payout-account  { bankCode, accountNumber, accountName }
GET   /users/me/payout-account
```

```ts
export class UsersService {
  findByIds(ids: string[]): Promise<UserSummary[]>;       // module khác nạp tên và ảnh
  getPayoutAccount(userId: string): Promise<PayoutAccount | null>; // G3-10 dùng
}
```

**Yêu cầu bảo mật.** Số tài khoản ngân hàng nằm trong danh sách trường **cấm ghi log** ở Mục 11. Endpoint `GET /users/:id` chỉ trả tên và ảnh, tuyệt đối không trả email hay số tài khoản của người khác.

**Không thuộc gói này.** Không quản lý nhóm. Không xử lý tải ảnh lên object storage — thống nhất với G1-3 xem ai làm dịch vụ tải ảnh dùng chung; đề nghị để G1-3 làm vì nhóm cũng cần ảnh đại diện.

**Kiểm thử bắt buộc.**

- `GET /users/:id` không lộ email và số tài khoản
- Lưu tài khoản nhận tiền rồi đọc lại, số tài khoản không xuất hiện trong log
- `PATCH /users/me` không cho sửa email hay id

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-3 · Nhóm và thành viên

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-1, G0-4, G1-1, G1-2 |
| **Chặn** | G1-4, G1-6, G1-7, G1-8, G1-11, G2-2, G2-3, G2-6 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Tạo và quản lý nhóm chi tiêu, quản lý tư cách thành viên và vai trò. Đây là gói chặn nhiều thứ nhất sau G0-1, nên cần làm sớm.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/groups/**`

**Giao diện công khai.**

```
POST   /groups                    { name, type, avatarUrl? }
GET    /groups                                              -> nhóm mình đang tham gia
GET    /groups/:id
PATCH  /groups/:id                { name?, type?, avatarUrl? }   [OWNER]
POST   /groups/:id/members        { userId }                     [OWNER]
DELETE /groups/:id/members/:memberId                             [OWNER]
POST   /groups/:id/archive                                       [OWNER]
POST   /uploads/image             multipart                      -> { url }
```

```ts
export class GroupsService {
  // Module khác dùng để kiểm quyền và nạp danh sách thành viên
  getActiveMembers(groupId: string): Promise<GroupMember[]>;
  getMembership(groupId: string, userId: string): Promise<GroupMember | null>;
  assertGroupWritable(groupId: string): Promise<void>; // ném lỗi nếu nhóm đã lưu trữ hoặc đã chốt sổ
}
```

**Quy tắc phải thực thi.** QT-08 (không xóa thành viên còn số dư khác 0), QT-09 (không xóa nhóm, chỉ lưu trữ, và chỉ khi mọi số dư bằng 0).

**Phụ thuộc vòng cần xử lý.** QT-08 và QT-09 cần biết số dư, mà số dư là G1-6 — trong khi G1-6 lại cần G1-3 để biết danh sách thành viên. Cách gỡ: G1-3 khai một interface `BalanceChecker` với một hàm `assertAllZero(groupId)` và `assertMemberZero(groupId, memberId)`, cài đặt tạm thời luôn trả về hợp lệ. Khi G1-6 xong thì thay bằng cài đặt thật. **Tuyệt đối không được quên bước thay** — thêm một ca kiểm thử ở G1-9 canh việc này.

**Không thuộc gói này.** Không làm mời qua QR và deep link (G2-2). Không làm chuyển quyền chủ nhóm và rời nhóm (G2-6) — hai việc đó có ràng buộc riêng và đặt ở Đợt 2. Không làm nhãn nhóm (G2-3).

**Kiểm thử bắt buộc.**

- Người ngoài nhóm gọi `GET /groups/:id` → 403
- `MEMBER` thường gọi `PATCH /groups/:id` → 403
- Xóa thành viên còn số dư khác 0 → bị từ chối (ca Tầng 2 của đặc tả)
- Lưu trữ nhóm khi còn số dư khác 0 → bị từ chối
- Không tồn tại endpoint `DELETE /groups/:id` — kiểm bằng cách gọi thử và mong đợi 404 hoặc 405
- Người đã rời nhóm vẫn còn trong lịch sử: `getActiveMembers` không trả về họ, nhưng bản ghi `GROUP_MEMBER` vẫn còn

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] `BalanceChecker` đã khai interface và có ghi chú `TODO(G1-6)` chỉ rõ chỗ phải thay
- [ ] Tải ảnh lên hoạt động, ảnh nhóm hiển thị được từ mobile
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-4 · Khoản chi và bốn kiểu chia

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-1, G0-2, G0-4, G1-3 |
| **Chặn** | G1-5, G1-6, G1-7, G1-8, G1-9, G1-12, G2-4 |
| **Ước lượng** | 7 ngày công |

**Mục tiêu.** Lõi tài chính. Tạo, sửa, xóa khoản chi với bốn kiểu chia, vòng đời trạng thái đầy đủ, khóa lạc quan, và khoản chi điều chỉnh.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/expenses/**`

**Giao diện công khai.**

```
POST   /groups/:id/expenses      { description, amount, paidByMemberId, spentAt,
                                   category, receiptUrl?, split }
GET    /groups/:id/expenses      ?limit=&cursor=
GET    /expenses/:id                                    -> kèm shares và khoản chi điều chỉnh liên quan
PATCH  /expenses/:id             { ...trường sửa, version }
DELETE /expenses/:id
POST   /expenses/:id/adjustment  { delta, reason }       -> tạo khoản chi điều chỉnh
```

```ts
export class ExpensesService {
  // G1-6 dùng để tính số dư
  getActiveExpensesForBalance(groupId: string): Promise<ExpenseForBalance[]>;
  // G1-7 gọi khi một thanh toán chuyển sang COMPLETED
  lockAllActiveExpenses(groupId: string, manager: EntityManager): Promise<number>;
  // G1-5 gọi khi có phản đối
  markDisputed(expenseId: string, manager: EntityManager): Promise<void>;
  markUndisputed(expenseId: string, manager: EntityManager): Promise<void>;
  // G1-7 gọi trước khi cho tạo thanh toán (QT-17)
  hasUnresolvedDisputes(groupId: string): Promise<boolean>;
}
```

**Quy tắc phải thực thi.** QT-01, QT-03, QT-04, QT-05, QT-06, QT-19, QT-24.

**Vòng đời trạng thái phải cài đúng** (sơ đồ ở Mục 7.4):

`ACTIVE` → `ACTIVE` (sửa) · `ACTIVE` → `DELETED` · `ACTIVE` ↔ `DISPUTED` · `ACTIVE` → `LOCKED` · `LOCKED` là ngõ cụt, chỉ sửa được bằng khoản chi điều chỉnh mới.

**Ba điểm dễ sai, cần đọc kỹ đặc tả trước khi code:**

1. **Phạm vi khóa.** Khi một thanh toán trong nhóm chuyển sang hoàn tất, **mọi** khoản chi đang `ACTIVE` tại thời điểm đó chuyển sang `LOCKED` — không phải chỉ khoản chi liên quan. Lý do: số dư là con số tổng hợp từ toàn bộ khoản chi. Khoản chi tạo **sau** thời điểm thanh toán vẫn ở `ACTIVE`.
2. **Xóa là xóa mềm.** Khoản chi bị xóa vẫn hiện trong nhật ký, chỉ ngừng tham gia tính số dư.
3. **Khóa lạc quan.** `PATCH` phải kèm `version`. Không khớp thì trả `409 VERSION_CONFLICT` với thông điệp "khoản chi vừa được người khác thay đổi, hãy xem lại". Không có cơ chế này, hai người sửa cùng lúc thì một người ghi đè người kia mà không ai biết — với dữ liệu tài chính, đó là mất tiền im lặng.

**Ghi khoản chi hộ người khác.** Cho phép A ghi "B đã trả tiền taxi". Khi đó `paidByMemberId` khác người tạo. Hệ thống ghi rõ trong nhật ký ai là người nhập liệu, và đẩy job thông báo cho B để B phản đối nếu sai.

**Toàn bộ ghi dữ liệu nằm trong một transaction** (Mục 9.1): ghi `EXPENSE`, ghi nhiều dòng `EXPENSE_SHARE`, ghi `LEDGER_ENTRY`. Đẩy job thông báo nằm **ngoài** transaction và bất đồng bộ — lỗi thông báo không được phép làm hỏng việc ghi khoản chi.

**Không thuộc gói này.** Không tự cài đặt lại thuật toán chia — gọi `computeShares` của G0-2. Không làm bình luận (G1-5). Không làm tìm kiếm và lọc nâng cao (G2-4) — gói này chỉ cần phân trang theo con trỏ đơn giản.

**Kiểm thử bắt buộc.** Phần lớn ca kiểm thử của gói này do **G1-9 viết, không phải người làm gói này viết**. Người làm gói tự viết ca đường thuận cơ bản; G1-9 viết ca biên và ca vi phạm quy tắc.

**Xong khi.**

- [ ] Bốn kiểu chia đều tạo được khoản chi và tổng phần chia bằng đúng số tiền
- [ ] Vòng đời trạng thái khớp đúng sơ đồ Mục 7.4, gồm cả phạm vi khóa toàn nhóm
- [ ] `PATCH` sai `version` trả 409
- [ ] Khoản chi điều chỉnh liên kết ngược đúng và `delta` cho phép âm
- [ ] Transaction rollback sạch khi ghi share lỗi giữa chừng
- [ ] Bộ kiểm thử của G1-9 xanh
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-5 · Bình luận và phản đối khoản chi

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-4 |
| **Chặn** | G1-7 (QT-17), G1-14 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Luồng bình luận trên từng khoản chi, cộng cơ chế phản đối đưa khoản chi sang trạng thái `DISPUTED`.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/expenses/comments/**`

**Giao diện công khai.**

```
GET    /expenses/:id/comments
POST   /expenses/:id/comments      { content, isObjection, objectionReason? }
DELETE /comments/:id                                  -> chỉ người viết, xóa mềm
POST   /comments/:id/withdraw                         -> rút phản đối
```

**Quy tắc phải thực thi.** QT-16, QT-17, QT-18.

**Năm hành vi phải cài đúng** (Mục 7.4):

1. Khoản chi bị phản đối chuyển sang `DISPUTED` và hiển thị nổi bật cho **toàn nhóm**, không chỉ hai người liên quan.
2. Hệ thống thông báo cho người tạo khoản chi.
3. Khoản chi `DISPUTED` **vẫn tiếp tục tham gia tính số dư** (QT-16). Phản đối là tín hiệu cần xử lý, không phải lệnh tạm ngưng. Nếu tự động loại khoản chi tranh chấp khỏi số dư, một người có thể phản đối bừa để né nợ.
4. **Chặn tạo thanh toán mới trong nhóm** khi còn khoản chi `DISPUTED` chưa giải quyết (QT-17). Lý do: thanh toán sẽ khóa toàn bộ khoản chi `ACTIVE`, khiến tranh chấp không còn sửa được nữa.
5. Chỉ **thành viên bị ảnh hưởng** mới được phản đối (QT-18): người được ghi là đã trả, hoặc người phải chịu một phần trong khoản chi đó. Người ngoài không được.

**Tranh chấp kết thúc khi:** người phản đối rút phản đối, hoặc người tạo sửa lại khoản chi cho đúng, hoặc người tạo xóa nó. Mọi bước đều ghi vào nhật ký nhóm.

**Không thuộc gói này.** Không làm giao diện (G1-14). Không gửi thông báo thật — chỉ đẩy job vào hàng đợi; worker là G3-3.

**Kiểm thử bắt buộc.**

- Người không bị ảnh hưởng bởi khoản chi bấm phản đối → bị từ chối (ca Tầng 2 của đặc tả)
- Khoản chi `DISPUTED` vẫn được tính vào số dư — so số dư trước và sau khi phản đối, không đổi
- Rút phản đối → khoản chi quay lại `ACTIVE`
- Người tạo sửa khoản chi đang `DISPUTED` → tự chuyển về `ACTIVE`
- Khoản chi `LOCKED` bị phản đối → cho phép phản đối nhưng không cho sửa; kiểm rằng hệ thống hướng người dùng sang khoản chi điều chỉnh

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] `hasUnresolvedDisputes` trả đúng và đã được G1-7 gọi
- [ ] Mọi thay đổi trạng thái phản đối đều sinh `LEDGER_ENTRY`
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-6 · Số dư và thuật toán tối ưu thanh toán

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-2, G1-3, G1-4 |
| **Chặn** | G1-7, G1-13, G2-6, G4-1 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Tính số dư từng thành viên và sinh gợi ý thanh toán tối ưu. Gói này chủ yếu là lắp ráp — thuật toán đã có ở G0-2, việc ở đây là lấy đúng dữ liệu và làm nó đủ nhanh.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/balances/**`

**Giao diện công khai.**

```
GET /groups/:id/balances      -> [{ memberId, user, balance }]  (balance là string, có thể âm)
GET /groups/:id/settlements/suggestions -> [{ fromMemberId, toMemberId, amount }]
```

```ts
export class BalancesService implements BalanceChecker {
  getBalances(groupId: string): Promise<Record<string, MoneyString>>;
  assertAllZero(groupId: string): Promise<void>;                  // QT-09, QT-21
  assertMemberZero(groupId: string, memberId: string): Promise<void>; // QT-07, QT-08
  invalidateCache(groupId: string): Promise<void>;
}
```

**Quy tắc phải thực thi.** QT-02 — tổng số dư của mọi thành viên trong một nhóm luôn bằng 0.

**Hai ràng buộc kiến trúc không được vi phạm** (Mục 6.1 và 6.5):

1. **Số dư không được lưu trữ.** Nó là hàm thuần tính lại từ dữ liệu gốc mỗi khi cần. Nếu phát sinh vấn đề hiệu năng, giải pháp là **bộ nhớ đệm có khóa vô hiệu**, tuyệt đối không phải một cột số dư ghi trong bảng.
2. **Gợi ý thanh toán không được lưu vào cơ sở dữ liệu.** Tính lại mỗi lần người dùng mở màn hình. Chỉ khi người dùng thực sự bấm thanh toán mới sinh bản ghi `SETTLEMENT`.

**Bộ nhớ đệm Redis.** Khóa `balances:{groupId}`, vô hiệu khi có bất kỳ thay đổi nào về khoản chi, phần chia, thanh toán hoặc thành viên. Đây là điểm dễ sai: **liệt kê ra giấy toàn bộ sự kiện phải gọi `invalidateCache`** rồi rà lại từng module một. Bỏ sót một sự kiện nghĩa là người dùng nhìn thấy số dư cũ — với dữ liệu tài chính đó là lỗi nghiêm trọng, không phải lỗi hiển thị.

**Thay thế cài đặt tạm của G1-3.** Gói này thay `BalanceChecker` giả bằng cài đặt thật. Đây là bước bắt buộc, đừng bỏ quên.

**Không thuộc gói này.** Không tự cài đặt lại thuật toán — gọi `computeBalances` và `suggestSettlements` của G0-2. Không tạo bản ghi thanh toán (G1-7).

**Kiểm thử bắt buộc.**

- Nhóm có khoản chi và thanh toán lẫn lộn → tổng số dư bằng 0
- Sau khi tạo khoản chi, `GET /groups/:id/balances` trả số mới ngay — chứng minh cache đã vô hiệu
- Sau khi ghi nhận thanh toán, cache cũng vô hiệu
- Khoản chi đã xóa mềm không tham gia tính số dư
- Người đã rời nhóm nhưng có lịch sử vẫn xuất hiện đúng trong số dư lịch sử
- Đo thời gian với nhóm 20 thành viên và 500 khoản chi → dưới 500ms ở phân vị 95 (yêu cầu Mục 11)

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Không có cột số dư nào trong lược đồ, không có bảng gợi ý thanh toán nào
- [ ] Danh sách sự kiện gọi `invalidateCache` đã viết ra và đã rà lại với người làm G1-4 và G1-7
- [ ] `BalanceChecker` giả ở G1-3 đã bị thay bằng cài đặt thật
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-7 · Thanh toán thủ công và cơ chế khóa khoản chi

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-4, G1-5, G1-6 |
| **Chặn** | G1-13, G3-2, G4-1 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Ghi nhận thanh toán bằng đường thủ công hai bước, và kích hoạt cơ chế khóa khoản chi khi thanh toán hoàn tất. Đây là **đường lui bắt buộc** — kịch bản demo không được phụ thuộc hoàn toàn vào webhook ở Đợt 3.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/settlements/**`

**Giao diện công khai.**

```
POST /groups/:id/settlements/manual  { toMemberId, amount }  -> người trả bấm "Tôi đã chuyển"
POST /settlements/:id/confirm                                -> người nhận bấm "Xác nhận đã nhận"
POST /settlements/:id/cancel                                 -> hủy khi chưa xác nhận
GET  /groups/:id/settlements         ?status=
GET  /settlements/:id
```

```ts
export class SettlementsService {
  // G3-2 gọi khi webhook về, tái dùng toàn bộ logic hoàn tất và khóa
  completeSettlement(
    settlementId: string,
    actualAmount: MoneyString,
    manager: EntityManager,
  ): Promise<Settlement>;
}
```

**Quy tắc phải thực thi.** QT-05, QT-13, QT-17.

**Ba điểm phải cài đúng:**

1. **Hai bước, không phải một.** Người trả bấm "Tôi đã chuyển", người nhận bấm "Xác nhận đã nhận". Chỉ khi cả hai bước hoàn tất thì thanh toán mới được ghi nhận và mới kích hoạt khóa.
2. **Chặn khi còn tranh chấp.** Gọi `hasUnresolvedDisputes` của G1-5 trước khi cho tạo thanh toán. Còn tranh chấp thì trả `409 GROUP_HAS_DISPUTES` (QT-17).
3. **Khóa toàn nhóm khi hoàn tất.** Gọi `lockAllActiveExpenses` của G1-4 **trong cùng transaction** với việc chuyển trạng thái thanh toán. Nửa vời sẽ để lại một nhóm có thanh toán hoàn tất mà khoản chi vẫn sửa được.

**Thiết kế `completeSettlement` để tái dùng.** Đợt 3 sẽ gọi chính hàm này từ webhook (G3-2), với `actualAmount` là số tiền thực nhận có thể khác số dự kiến (QT-13). Vì vậy hàm phải nhận số tiền làm tham số chứ không đọc từ bản ghi thanh toán, và phải nhận `EntityManager` để chạy trong transaction của người gọi.

**Không thuộc gói này.** Không làm cổng thanh toán giả (G3-1). Không nhận webhook (G3-2). Không sinh mã QR.

**Kiểm thử bắt buộc.**

- Sửa khoản chi đã `LOCKED` → bị từ chối (ca Tầng 2 của đặc tả)
- Tạo thanh toán khi nhóm còn khoản chi `DISPUTED` → bị từ chối
- Thanh toán hoàn tất → **mọi** khoản chi `ACTIVE` của nhóm chuyển sang `LOCKED`, không chỉ khoản liên quan
- Khoản chi tạo **sau** thời điểm thanh toán vẫn ở `ACTIVE`
- Người nhận xác nhận nhưng transaction lỗi giữa chừng → rollback sạch, khoản chi **không** bị khóa
- Người thứ ba không liên quan bấm `confirm` → 403

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] `completeSettlement` nhận `actualAmount` và `EntityManager` làm tham số, sẵn sàng cho G3-2
- [ ] Mọi bước đều sinh `LEDGER_ENTRY`
- [ ] Cache số dư được vô hiệu sau khi hoàn tất
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G1-8 · Nhật ký nhóm

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-3, G1-4 |
| **Chặn** | G1-14 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Sổ nhật ký **chỉ thêm, không sửa, không xóa** ghi lại mọi thao tác ảnh hưởng tới tài chính nhóm. Đây là trụ thứ tư trong bốn mục tiêu của hệ thống ở Mục 1 đặc tả: minh bạch và truy vết được.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/ledger/**`

**Giao diện công khai.**

```
GET /groups/:id/ledger   ?limit=&cursor=&actorId=&entryType=
```

```ts
export class LedgerService {
  // Mọi module gọi hàm này TRONG transaction của mình
  append(entry: {
    groupId: string;
    actorMemberId: string;
    entryType: LedgerEntryType;
    targetId: string;
    before: unknown | null;   // ảnh chụp dữ liệu trước
    after:  unknown | null;   // ảnh chụp dữ liệu sau
  }, manager: EntityManager): Promise<void>;
}
```

**Quy tắc phải thực thi.** QT-10 — nhật ký không có API sửa hoặc xóa, với **mọi** vai trò, kể cả chủ nhóm và quản trị viên.

**Các sự kiện phải ghi** (Mục 7.8): tạo, sửa, xóa khoản chi; phản đối và rút phản đối; ghi nhận và xác nhận thanh toán; thêm và xóa thành viên; chuyển quyền chủ nhóm; thay đổi quy tắc định kỳ; chốt sổ và mở lại.

**Cách bảo đảm không ai quên gọi.** Đây là rủi ro chính của gói này: nhật ký thiếu bản ghi thì không ai phát hiện cho tới lúc bảo vệ. Hai biện pháp:

1. Định nghĩa enum `LedgerEntryType` liệt kê đủ mọi sự kiện ngay từ đầu, để danh sách trở nên hữu hình.
2. G1-9 viết một ca kiểm thử cho **mỗi** giá trị của enum, chạy hành động tương ứng rồi kiểm nhật ký có đúng một bản ghi mới.

**Không thuộc gói này.** Không làm giao diện (G1-14). Không làm trang quản trị (G2-7).

**Kiểm thử bắt buộc.**

- Không tồn tại endpoint `PATCH` hay `DELETE` nào trên `/ledger` — gọi thử và mong đợi 404 hoặc 405
- Chủ nhóm cũng không xóa được bản ghi nhật ký
- Mọi thành viên nhóm đều đọc được toàn bộ nhật ký, kể cả bản ghi do người khác tạo
- `append` chạy trong transaction của người gọi: transaction rollback thì bản ghi nhật ký cũng biến mất
- Một ca cho mỗi giá trị `LedgerEntryType`

**Xong khi.**

- [ ] Năm nhóm ca kiểm thử trên xanh
- [ ] Enum `LedgerEntryType` phủ đủ danh sách sự kiện ở Mục 7.8
- [ ] Đã rà cùng người làm G1-4, G1-5, G1-7 rằng mọi thao tác ghi của họ đều gọi `append`
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

## Làn Kiểm thử

### G1-9 · Bộ kiểm thử lõi tài chính

| | |
|---|---|
| **Làn** | Kiểm thử |
| **Phụ thuộc** | G1-4, G1-6, G1-7 (viết song song, chạy được khi mã tương ứng xong) |
| **Chặn** | Cổng nghiệm thu Đợt 1 |
| **Ước lượng** | 8 ngày công |

**Ràng buộc gán người bắt buộc.** Gói này **phải** do người khác với người viết G1-4, G1-5, G1-6, G1-7. Đặc tả ghi rõ ở Mục 12: "người viết lõi tài chính không viết kiểm thử cho chính mình. Đây là nơi dễ sai nhất và cũng là nơi cần con mắt thứ hai nhất."

**Mục tiêu.** Viết toàn bộ kiểm thử Tầng 2 (tích hợp) cho lõi tài chính, và bổ sung các ca Tầng 1 mà G0-2 chưa phủ ở mức tích hợp.

**Phạm vi file (sở hữu độc quyền).** `backend/test/financial/**`

**Danh sách ca bắt buộc.** Lấy nguyên từ Tầng 2 Mục 13 của đặc tả, phần thuộc Đợt 1:

- Tạo khoản chi lỗi giữa chừng → transaction rollback sạch, không để lại dữ liệu rác
- Sửa khoản chi đã `LOCKED` → bị từ chối
- Rời nhóm khi số dư khác 0 → bị từ chối
- Xóa thành viên còn nợ → bị từ chối
- Đăng xuất rồi dùng lại refresh token cũ → bị từ chối
- Hai yêu cầu sửa cùng khoản chi với cùng số phiên bản → yêu cầu đến sau bị từ chối
- Tạo thanh toán khi nhóm còn khoản chi `DISPUTED` → bị từ chối
- Người không bị ảnh hưởng bởi khoản chi bấm phản đối → bị từ chối
- Gửi số tiền có phần thập phân `"1.5"` qua API → DTO từ chối; **kèm một ca ghi thẳng xuống cơ sở dữ liệu** để chứng minh cột `decimal(20, 0)` làm tròn âm thầm, tức lớp chặn ở DTO là bắt buộc chứ không thừa
- Ghi số tiền âm xuống cột không âm → ràng buộc `CHECK (amount >= 0)` từ chối

**Ca bổ sung do gói này tự đề xuất** (không có trong đặc tả nhưng cần thiết):

- `BalanceChecker` ở G1-3 đã bị thay bằng cài đặt thật — kiểm bằng cách xóa thành viên còn nợ và mong đợi bị từ chối
- Một ca cho mỗi giá trị `LedgerEntryType`, xác nhận nhật ký không bỏ sót sự kiện nào
- Một kịch bản đầu-cuối: tạo nhóm 4 người, 6 khoản chi đủ 4 kiểu chia, chạy netting, ghi nhận thanh toán thủ công, kiểm tổng số dư về 0 và mọi khoản chi đã `LOCKED`

**Không thuộc gói này.** Không sửa mã của module khác. Phát hiện lỗi thì mở issue gắn mã gói tương ứng, người sở hữu gói đó sửa.

**Xong khi.**

- [ ] Toàn bộ ca trên đã viết và xanh trên CI
- [ ] Mỗi ca có một dòng chú thích ghi rõ nó kiểm quy tắc QT-xx nào
- [ ] Kịch bản đầu-cuối chạy được trên cơ sở dữ liệu sạch bằng một lệnh

---

## Làn Mobile

### G1-10 · Đăng nhập và quản lý phiên

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G0-5, G0-3 (chạy trên mock trước) |
| **Chặn** | G1-11 và mọi màn hình cần đăng nhập |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Màn hình đăng nhập, tự động khôi phục phiên khi mở lại ứng dụng, và đăng xuất.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/auth/**`

**Nội dung.**

- Màn hình đăng nhập có nút Google Sign-In và ô đăng nhập demo bằng email và mật khẩu — ô demo chỉ hiện khi build ở chế độ debug hoặc khi bật cờ, để bản chính thức không lộ đường này.
- Khởi động ứng dụng: đọc token đã lưu, thử `GET /users/me`, thành công thì vào thẳng màn hình chính, thất bại thì về màn hình đăng nhập.
- Đăng xuất: gọi `POST /auth/logout` **rồi mới** xóa token trên thiết bị. Gọi ngược thứ tự thì server không thu hồi được (QT-14).
- Màn hình chờ khi đang khôi phục phiên, không để người dùng nhìn thấy màn hình đăng nhập chớp qua.

**Không thuộc gói này.** Không làm `TokenStorage` và `AuthInterceptor` (G0-5 đã làm). Không làm màn hình hồ sơ.

**Kiểm thử bắt buộc.**

- Widget test: màn hình đăng nhập hiển thị lỗi khi `AuthFailure`
- Test luồng khôi phục phiên: có token hợp lệ → vào màn hình chính; token hỏng → về đăng nhập
- Đăng xuất gọi API trước khi xóa token cục bộ — kiểm bằng mock

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Đăng nhập Google chạy được trên **thiết bị Android thật**
- [ ] Đăng nhập demo chạy được với tài khoản seed
- [ ] Đóng và mở lại ứng dụng vẫn giữ nguyên phiên

---

### G1-11 · Danh sách nhóm và chi tiết nhóm

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G0-5, G1-10 |
| **Chặn** | G1-12, G1-13, G2-9 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Màn hình chính của ứng dụng: danh sách nhóm, tạo nhóm, chi tiết nhóm với danh sách khoản chi phân trang.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/groups/**`

**Nội dung.**

- Danh sách nhóm kèm số dư của mình trong từng nhóm, tô màu theo dấu (dương là được nhận, âm là đang nợ).
- Tạo nhóm: tên, loại, ảnh đại diện.
- Chi tiết nhóm có ba tab: khoản chi, số dư, nhật ký. Tab số dư do G1-13 lấp, tab nhật ký do G1-14 lấp — gói này dựng khung tab và điều hướng.
- Danh sách khoản chi cuộn vô hạn theo con trỏ, kéo xuống để tải lại.
- Màn hình quản lý thành viên: xem danh sách, chủ nhóm thêm và xóa được người.
- Trạng thái rỗng, trạng thái đang tải, trạng thái lỗi — dùng `AsyncValueView` và `EmptyStateView` của G0-5, không tự viết lại.

**Không thuộc gói này.** Không làm màn hình tạo khoản chi (G1-12). Không làm nhãn nhóm (G2-9). Không làm mời qua QR (G2-8).

**Kiểm thử bắt buộc.**

- Widget test cho danh sách nhóm ở ba trạng thái: rỗng, có dữ liệu, lỗi
- Cuộn vô hạn: tải trang thứ hai không lặp bản ghi của trang thứ nhất
- Tiền hiển thị qua `MoneyText`, không tự định dạng — kiểm bằng cách tìm chuỗi `toString()` trên số trong mã

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Chạy được trên backend thật, không chỉ mock
- [ ] Không có chỗ nào chuyển chuỗi tiền sang `double`
- [ ] `flutter analyze` sạch

---

### G1-12 · Màn hình chia tiền

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G0-2 (bản Dart), G0-5, G1-11 |
| **Chặn** | Không |
| **Ước lượng** | 7 ngày công |

**Mục tiêu.** Màn hình phức tạp nhất phía giao diện của cả đồ án: tạo và sửa khoản chi với bốn kiểu chia, có xem trước phần chia tính ngay tại thiết bị.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/expenses/**`

**Nội dung.**

- Nhập: mô tả, số tiền, người đã trả (mặc định là mình, đổi được để **ghi hộ người khác**), thời điểm chi, danh mục, ảnh hóa đơn.
- Bốn kiểu chia, mỗi kiểu một giao diện riêng:
  - **Chia đều** — danh sách thành viên có ô đánh dấu
  - **Số tiền cụ thể** — ô nhập tiền cho từng người, hiện tổng đang nhập và phần còn thiếu hoặc thừa
  - **Theo phần trăm** — thanh trượt hoặc ô nhập, hiện tổng phần trăm hiện tại
  - **Theo suất** — bộ tăng giảm số suất cho từng người
- **Xem trước phần chia tính ngay tại thiết bị** bằng `computeShares` của G0-2 bản Dart. Người dùng thấy ngay ai chịu bao nhiêu trước khi bấm lưu. Đây là lý do tồn tại của bản Dart — xem Mục 4.2 tài liệu tổng quan.
- **Không tự sửa dữ liệu sai.** Tổng phần trăm 99% thì hiện lỗi ở đúng dòng đó và **vô hiệu nút lưu**, tuyệt đối không im lặng làm tròn (Mục 6.4).
- Sửa khoản chi: gửi kèm `version`; nhận `409 VERSION_CONFLICT` thì hiện hộp thoại "khoản chi vừa được người khác thay đổi, hãy xem lại" kèm nút tải lại.
- Khoản chi `LOCKED`: ẩn nút sửa và xóa, thay bằng nút "Tạo khoản chi điều chỉnh" kèm giải thích ngắn tại sao.
- Màn hình chi tiết khoản chi hiển thị hai bản ghi liên kết khi có khoản chi điều chỉnh, để người dùng hiểu điều gì đã xảy ra (Mục 7.4).

**Không thuộc gói này.** Không làm bình luận và phản đối (G1-14). Không làm bộ lọc (G2-10).

**Kiểm thử bắt buộc.**

- Widget test cho từng kiểu trong bốn kiểu chia: nhập vào, xem trước ra đúng
- Tổng phần trăm 99% → nút lưu bị vô hiệu và có thông báo lỗi
- Tổng số tiền cụ thể lệch → nút lưu bị vô hiệu
- Chia đều 100.000 cho 3 → xem trước hiện `33.334 / 33.333 / 33.333`, người trả nhận phần dư
- Nhận `409` khi lưu → hiện hộp thoại xung đột phiên bản
- Khoản chi `LOCKED` → không có nút sửa

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Xem trước tại thiết bị khớp **chính xác** với kết quả server trả về — kiểm bằng một ca đầu-cuối trên backend thật
- [ ] Không có chỗ nào chuyển chuỗi tiền sang `double`
- [ ] Chạy mượt trên thiết bị thật với nhóm 20 thành viên

---

### G1-13 · Số dư và gợi ý thanh toán

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G0-2 (bản Dart), G1-11 |
| **Chặn** | G3-10 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Tab số dư trong chi tiết nhóm, danh sách gợi ý thanh toán tối ưu, và luồng ghi nhận thanh toán thủ công hai bước.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/balances/**`

**Nội dung.**

- Danh sách số dư từng thành viên, sắp xếp theo giá trị, tô màu theo dấu, kèm chú thích ngắn "dương nghĩa là nhóm đang nợ bạn".
- Danh sách gợi ý thanh toán: "A chuyển cho C 100.000". Mỗi dòng có nút "Tôi đã chuyển" nếu người dùng là bên trả.
- Luồng thủ công hai bước: bấm "Tôi đã chuyển" tạo bản ghi chờ; bên nhận thấy thông báo và bấm "Xác nhận đã nhận".
- Danh sách thanh toán đang chờ xác nhận, có nút hủy khi chưa xác nhận.
- Nhóm còn khoản chi `DISPUTED`: nút thanh toán bị vô hiệu, kèm giải thích "còn khoản chi đang tranh chấp, giải quyết xong mới thanh toán được" và liên kết tới khoản chi đó (QT-17).
- Màn hình có một dòng giải thích ngắn về thuật toán: "hệ thống gợi ý cách chuyển ít lần nhất". Trình bày trung thực rằng đây là thuật toán xấp xỉ là điểm cộng khi bảo vệ (Mục 6.5).

**Không thuộc gói này.** Không làm QR thanh toán (G3-10). Không làm thống kê (G2-11).

**Kiểm thử bắt buộc.**

- Widget test: danh sách số dư tô đúng màu theo dấu
- Nhóm đã cân bằng → hiện trạng thái rỗng "nhóm đã cân bằng", không hiện danh sách gợi ý trống trơn
- Nhóm còn tranh chấp → nút thanh toán bị vô hiệu kèm giải thích
- Luồng hai bước: bấm "Tôi đã chuyển" rồi kiểm bản ghi ở trạng thái chờ

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] Ví dụ A nợ B, B nợ C hiển thị đúng **một** gợi ý A chuyển cho C
- [ ] Chạy được trên backend thật

---

### G1-14 · Bình luận, phản đối và nhật ký nhóm

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G1-11, G1-12 |
| **Chặn** | Không |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Luồng bình luận trên khoản chi, nút phản đối, và tab nhật ký nhóm.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/comments/**` và `mobile/lib/features/ledger/**`

**Nội dung.**

- Luồng bình luận ở cuối màn hình chi tiết khoản chi, có ô nhập.
- Nút "Tôi không đồng ý" kèm ô nhập lý do bắt buộc. Nút này **chỉ hiện với thành viên bị ảnh hưởng** — người được ghi là đã trả, hoặc người phải chịu một phần (QT-18). Người khác không thấy nút.
- Khoản chi `DISPUTED` hiển thị nổi bật trong danh sách khoản chi cho **toàn nhóm** thấy, kèm huy hiệu và màu cảnh báo.
- Người đã phản đối thấy nút "Rút phản đối".
- Tab nhật ký: dòng thời gian các sự kiện, mỗi dòng ghi ai làm gì lúc nào. Với sự kiện sửa, cho phép mở rộng để xem giá trị trước và sau.
- Nhật ký **chỉ đọc**: không có nút xóa, không có nút sửa, kể cả với chủ nhóm (QT-10).

**Kiểm thử bắt buộc.**

- Widget test: nút phản đối không hiện với người không bị ảnh hưởng
- Khoản chi `DISPUTED` hiện huy hiệu trong danh sách
- Tab nhật ký không có nút xóa hay sửa nào

**Xong khi.**

- [ ] Ba ca kiểm thử trên xanh
- [ ] Kịch bản demo số 6 chạy được đầu-cuối: A ghi chi hộ B, B phản đối, hai bên trao đổi trong bình luận, A sửa lại, tranh chấp kết thúc

---

## Cổng nghiệm thu Đợt 1

- [ ] Toàn bộ ca kiểm thử Tầng 1 và Tầng 2 thuộc Đợt 1 **xanh trên CI**
- [ ] Ứng dụng chạy được trên **thiết bị Android thật**
- [ ] `npm run seed` dựng sẵn dữ liệu để demo ngay
- [ ] **Kịch bản demo số 1 chạy được đầu-cuối trên thiết bị thật:** nhóm du lịch 4 người, 6 khoản chi với đủ 4 kiểu chia, cân bằng công nợ bằng gợi ý tối ưu, ghi nhận thanh toán thủ công, mọi khoản chi chuyển sang `LOCKED`
- [ ] **Kịch bản demo số 6 chạy được:** ghi chi hộ người khác, người đó phản đối, trao đổi trong bình luận rồi giải quyết
- [ ] Tổng số dư mọi nhóm trong dữ liệu seed đều bằng 0, kiểm bằng một truy vấn SQL trực tiếp
- [ ] Không có cột số dư nào trong lược đồ, không có bảng gợi ý thanh toán nào
