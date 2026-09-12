# Đợt 0 — Nền móng

**Thời lượng:** Tuần 1 đến giữa tuần 2 · **Khối lượng:** ~22 ngày công · **Số gói:** 6
**Tổng quan và quy ước:** [phan-cong-tong-quan.md](2026-09-02-phan-cong-tong-quan.md)
**Đặc tả nguồn:** [design spec](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) — Mục 5, 6.6, 8, 10, 12

---

## Mục tiêu của đợt

Đợt này **không tạo ra tính năng nào người dùng nhìn thấy**. Nó tạo ra bốn thứ mà mọi đợt sau đều dựa vào, và nếu làm sai thì sửa rất đắt:

1. **Lược đồ cơ sở dữ liệu** — đặc tả cố ý không thiết kế bảng (Mục 5), nhóm phải tự làm. Sai lược đồ ở tuần 1 thì tuần 8 phải viết migration sửa dữ liệu thật.
2. **Nhân tính tiền** — toàn bộ giá trị tài chính của đồ án nằm ở đây. Mọi gói khác chỉ gọi lại nó.
3. **Hợp đồng API** — thứ cho phép làn mobile chạy song song thay vì ngồi chờ.
4. **Khung chung** — guard, interceptor, xử lý lỗi, để 5 người không mỗi người viết một kiểu.

Đây là đợt duy nhất mà **cả 5 người làm việc gần như độc lập hoàn toàn**. Sáu gói dưới đây gần như không chặn lẫn nhau, nên có thể khởi động cả sáu trong cùng một ngày.

### Thứ tự khẩn cấp

`G0-1` và `G0-2` khẩn nhất — chúng chặn nhiều gói nhất ở Đợt 1. `G0-3` khẩn nhì vì nó gỡ chặn cho cả làn mobile. `G0-6` có thể xong muộn hơn một chút nhưng phải xong trước khi có pull request đầu tiên của Đợt 1.

---

## G0-1 · Lược đồ cơ sở dữ liệu và migration đầu tiên

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | Không |
| **Chặn** | G1-1, G1-2, G1-3, G1-4, G1-5, G1-6, G1-7 — tức là gần như toàn bộ Đợt 1 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Biến mô hình khái niệm ở Mục 5 của đặc tả (13 thực thể, đã có sơ đồ quan hệ) thành bảng, cột, khóa, ràng buộc và index thật. Xuất ra **mỗi bảng một file migration**, timestamp tăng dần theo đúng thứ tự phụ thuộc khóa ngoại (17 file — xem danh sách bảng bên dưới), chạy được tuần tự từ cơ sở dữ liệu rỗng.

**Phạm vi file (sở hữu độc quyền).**

- `backend/src/database/migrations/**` — **độc quyền suốt 15 tuần**, không chỉ trong đợt này
- `backend/src/database/entities/**` — entity TypeORM dùng chung
- `docs/superpowers/specs/schema.md` — tài liệu lược đồ kèm sơ đồ quan hệ thực tế

**Quyết định đã chốt** (lý do đầy đủ nằm ở `schema.md`, tạo cùng lúc với migration):

- **Khóa chính: UUID** (`gen_random_uuid()`, cần `CREATE EXTENSION pgcrypto`). Lý do: thiết bị ngoại tuyến sinh id trước khi gửi lên (Mục 7.14, liên quan G3-8).
- **Xóa mềm: cột `status` dạng enum** (lưu bằng `varchar` + `CHECK`, không dùng kiểu `ENUM` của Postgres để thêm giá trị sau này chỉ cần sửa `CHECK` bằng migration, không cần `ALTER TYPE`). Áp dụng cho `users`, `groups`, `expenses`, `friend_requests`, `settlements`. Không có cột `deleted_at` ở đâu — không bảng nào trong hệ thống bị xóa cứng, trừ `friendships` (xóa bạn, Mục 7.2, không ảnh hưởng dữ liệu tài chính).
- `GROUP_MEMBER` là bảng nối có id riêng (không phải khóa chính ghép), vì mọi tính toán tài chính tham chiếu tới nó và người rời nhóm vẫn phải giữ lịch sử (Mục 5).
- Đơn vị thời gian: `timestamptz` cho mọi cột thời gian, không dùng `timestamp` trần.
- **Không có cột `delta`/bút toán điều chỉnh nào.** Mục 7.4 của đặc tả cố ý loại bỏ loại bút toán điều chỉnh riêng có tham chiếu ngược và số âm — sửa sai bằng một `EXPENSE` mới. Dòng yêu cầu cột `delta` cho "khoản chi điều chỉnh" từng có ở bản kế hoạch trước đã lỗi thời so với quyết định đó và được bỏ ở đây.

**Ràng buộc bắt buộc ở tầng cơ sở dữ liệu** (theo Mục 6.6 và QT-03):

- Mọi cột tiền: `DECIMAL(20, 0) NOT NULL CHECK (amount >= 0)` — riêng `recurring_rules.amount` được phép NULL (dịch vụ cần xác nhận số tiền, Mục 7.6), CHECK điều chỉnh thành `amount IS NULL OR amount >= 0`
- Cột số phiên bản của khoản chi (khóa lạc quan, QT-19): `INTEGER NOT NULL DEFAULT 1`
- Khóa duy nhất trên `idempotency_key` của webhook (QT-12, bảng `webhook_events`) và của thao tác ngoại tuyến (QT-23, bảng `idempotency_keys` — tách riêng vì hai nguồn phát sinh khác nhau)
- Khóa ngoại `ON DELETE RESTRICT` với mọi bảng tài chính — không cho xóa dây chuyền dữ liệu tiền. Ba ngoại lệ có chủ đích, không mang khóa ngoại: `ledger_entries` (mọi cột, vì `target_id` đa hình và để cả bảng nhất quán một kiểu), `webhook_events.ref_code` (phải ghi được cả webhook giả mạo/sai `ref_code` để làm bằng chứng demo), `idempotency_keys.target_id` (đa hình, giống `ledger_entries.target_id`)

**Index tối thiểu** (yêu cầu phi chức năng: nhóm 20 người và 500 khoản chi, đọc dưới 500ms ở phân vị 95):

- `expenses(group_id, spent_at DESC, id DESC)` — phục vụ phân trang theo con trỏ ở G2-4
- `expense_shares(expense_id)` và `expense_shares(group_member_id)`
- `settlements(group_id, status)`
- `ledger_entries(group_id, created_at DESC)`

**Giao diện công khai.** Các entity TypeORM trong `backend/src/database/entities/`, export qua một `index.ts` duy nhất. Mọi module ở Đợt 1 import từ đó. **Chưa làm** — migration đã xong nhưng entity còn để lại cho phần còn lại của gói này, vì được yêu cầu riêng là "chỉ viết migration".

**Không thuộc gói này.** Không viết repository, không viết service, không viết controller.

**Kiểm thử bắt buộc.**

- Chạy `migration:run` trên cơ sở dữ liệu rỗng rồi `migration:revert` **17 lần liên tiếp** (mỗi lần lùi đúng một bảng, theo thứ tự ngược) — cả hai chiều đều sạch, không lỗi.
- Một ca chứng minh `CHECK (amount >= 0)` từ chối giá trị âm (ghi thẳng bằng SQL, không qua service).
- Một ca chứng minh cột `DECIMAL(20, 0)` **làm tròn âm thầm** khi ghi `1.5` — đây là bằng chứng cho thấy lớp chặn ở DTO (QT-24, gói G0-2) là bắt buộc chứ không thừa. Đặc tả yêu cầu ca này ở Tầng 2 Mục 13.

**Xong khi.**

- [x] Migration chạy được cả hai chiều trên máy sạch — 17 file, `tsc --noEmit` và `eslint` sạch; đã chạy thật trên Postgres 17 (`migration:run` một lần tạo đủ 17 bảng, `migration:revert` gọi 17 lần liên tiếp đưa về đúng trạng thái rỗng ban đầu)
- [x] `schema.md` có sơ đồ quan hệ thực tế và đoạn lý do cho từng quyết định ở trên — xem [schema.md](../specs/schema.md)
- [x] Đủ 17 bảng: 13 thực thể gốc của Mục 5 (`users`, `friendships`, `friend_requests`, `groups`, `group_members`, `group_labels`, `group_label_map`, `expenses`, `expense_shares`, `settlements`, `payment_intents`, `ledger_entries`, `recurring_rules`) cộng 4 bảng phát sinh khi thiết kế chi tiết: `refresh_tokens`, `webhook_events`, `idempotency_keys`, `expense_categories` (danh mục khoản chi theo nhóm, phục vụ Mục 7.9/7.11 — không có trong 13 thực thể gốc vì Mục 5 không đặc tả bảng chi tiết)
- [x] Ba ca kiểm thử trên đều xanh — `CHECK (amount >= 0)` từ chối `-50000`; `UPDATE amount = 100000.5` làm tròn âm thầm thành `100001` đúng như dự đoán; hai chiều `run`/`revert` sạch (xem chi tiết ở `schema.md` Mục 5)
- [ ] Đã trình bày lược đồ cho cả nhóm trong một buổi họp, cả nhóm xác nhận — **chưa làm**, cần cả nhóm

**Còn thiếu ngoài checklist trên:** entity TypeORM (`backend/src/database/entities/**`) chưa viết — nằm ngoài phạm vi "chỉ viết migration" của lượt làm ra các file này.

---

## G0-2 · Nhân tính tiền (TypeScript + Dart + bộ dữ liệu vàng)

| | |
|---|---|
| **Làn** | Backend và Mobile |
| **Phụ thuộc** | Không |
| **Chặn** | G1-4, G1-5, G1-8, G1-11, G1-12 |
| **Ước lượng** | 5 ngày công (2 TypeScript, 2 Dart, 1 fixture) |

**Mục tiêu.** Cài đặt toàn bộ phép tính tiền của hệ thống thành một thư viện thuần, không phụ thuộc cơ sở dữ liệu, không phụ thuộc NestJS, không phụ thuộc Flutter. Đây là gói có mật độ kiểm thử cao nhất dự án.

Xem Mục 4.2 của [tài liệu tổng quan](2026-09-02-phan-cong-tong-quan.md) để hiểu vì sao gói này có hai bản cài đặt.

**Phạm vi file (sở hữu độc quyền).**

- `backend/src/common/money/**`
- `mobile/lib/core/money/**`
- `contracts/money-fixtures.json`

**Giao diện công khai — bản TypeScript.**

```ts
// Kiểu tiền đi qua tầng ứng dụng luôn là chuỗi chuẩn hóa (Mục 6.6)
export type MoneyString = string;

// Xác thực và chuẩn hóa. Ném lỗi nếu chuỗi không hợp lệ.
export function parseMoney(raw: string): bigint;
export function formatMoney(value: bigint): MoneyString;
export function isValidMoneyString(raw: string, opts?: { allowNegative?: boolean }): boolean;

export type SplitInput =
  | { kind: 'EQUAL';      participants: string[] }
  | { kind: 'EXACT';      amounts: Record<string, MoneyString> }
  | { kind: 'PERCENTAGE'; percents: Record<string, number> }
  | { kind: 'SHARES';     shares: Record<string, number> };

// Trả về phần chia của từng thành viên. Tổng luôn bằng đúng total.
// payerId nhận phần dư (QT-04). Ném SplitValidationError nếu đầu vào sai.
export function computeShares(
  total: MoneyString,
  payerId: string,
  input: SplitInput,
): Record<string, MoneyString>;

export interface BalanceInputs {
  paid:      Record<string, MoneyString>; // tiền đã trả hộ nhóm
  owed:      Record<string, MoneyString>; // phần phải chịu
  received:  Record<string, MoneyString>; // thanh toán đã nhận
  sent:      Record<string, MoneyString>; // thanh toán đã trả
}
// Số dư dương nghĩa là nhóm đang nợ người đó (Mục 6.1)
export function computeBalances(inputs: BalanceInputs): Record<string, MoneyString>;

export interface SettlementSuggestion {
  fromMemberId: string;
  toMemberId: string;
  amount: MoneyString;
}
// Thuật toán tham lam Mục 6.5. Sinh tối đa n-1 giao dịch.
export function suggestSettlements(
  balances: Record<string, MoneyString>,
): SettlementSuggestion[];
```

**Giao diện công khai — bản Dart.** Cùng ngữ nghĩa, đổi tên theo quy ước Dart: `parseMoney`, `formatMoney`, `computeShares`, `computeBalances`, `suggestSettlements`. Dùng `BigInt` của Dart. Kiểu `SplitInput` cài bằng sealed class.

**Quy tắc phải thực thi.** QT-01, QT-03, QT-04, QT-24.

**Quy ước chuỗi tiền phải cài đúng** (Mục 6.6): chỉ gồm chữ số `0` đến `9`; không dấu phân cách nghìn; không dấu thập phân; không khoảng trắng; không ký hiệu tiền tệ; không dạng mũ; không số 0 thừa ở đầu. `"0"` hợp lệ, `"007"` không. Riêng khoản chi điều chỉnh cho phép một dấu `-` đứng trước.

**Không thuộc gói này.** Không đụng tới cơ sở dữ liệu. Không viết DTO của NestJS (đó là G1-4). Không viết widget Flutter. Không xử lý đa tiền tệ.

**Kiểm thử bắt buộc — ít nhất 40 ca, mỗi bên đều phải có.** Danh sách dưới đây lấy nguyên từ Tầng 1 Mục 13 của đặc tả:

- Chia đều 100.000 cho 3 người → `33334 / 33333 / 33333`, người trả nhận phần dư
- Chia đều cho 1 người → toàn bộ số tiền
- Chia theo phần trăm tổng 99% → **ném lỗi**, không tự làm tròn
- Chia theo số tiền cụ thể lệch tổng → **ném lỗi**
- Chia theo suất với trọng số không đều → đúng tỷ lệ, phần dư về người trả
- Netting A nợ B, B nợ C → đúng **một** giao dịch A đến C
- Netting nhóm 6 người số dư lẫn lộn → số giao dịch nhỏ hơn hoặc bằng n trừ 1
- Netting khi mọi số dư bằng 0 → không sinh giao dịch nào
- Khứ hồi chuỗi qua `BigInt` với `"9007199254740993"` → giá trị không đổi; **chạy cùng ca đó qua `number` để làm đối chứng** cho thấy vì sao phải dùng `BigInt`. Ca đối chứng này là tài liệu, giữ nó lại trong bộ test
- Chuỗi không chuẩn hóa `"007"`, `"1 000"`, `"1e5"`, `"12.5"`, `""`, `"-0"` → từ chối ngay. Ca `"12.5"` quan trọng nhất
- **Kiểm thử theo thuộc tính:** sinh ngẫu nhiên 1.000 nhóm với khoản chi và cách chia ngẫu nhiên → tổng số dư bằng 0 trong **mọi** trường hợp. Dùng `fast-check` phía TypeScript, `glados` hoặc vòng lặp ngẫu nhiên có seed cố định phía Dart

**Bộ dữ liệu vàng `contracts/money-fixtures.json`.** Chứa ít nhất 30 bộ `{ mô tả, đầu vào, đầu ra mong đợi }` cho `computeShares` và `suggestSettlements`. Cả bộ test TypeScript lẫn bộ test Dart đều đọc file này và chạy qua toàn bộ. Đây là cơ chế duy nhất phát hiện hai bản cài đặt lệch nhau.

**Xong khi.**

- [ ] Cả hai bản đều xanh trên toàn bộ fixture vàng
- [ ] Property test 1.000 nhóm chạy được ở cả hai bên
- [ ] Đã có ca `"12.5"` bị từ chối và ca đối chứng `number` với số lớn hơn 2^53
- [ ] Không có `import` nào từ TypeORM, NestJS, Flutter hoặc Dio trong hai thư mục này
- [ ] `contracts/money-fixtures.json` được cả hai bộ test đọc, không sao chép nội dung

---

## G0-3 · Khung endpoint và mock server bằng Swagger tự sinh

| | |
|---|---|
| **Làn** | Backend và Mobile (làm chung, một người chủ trì) |
| **Phụ thuộc** | G0-1 (để biết hình dạng dữ liệu) — có thể chạy song song từ ngày 2 |
| **Chặn** | Toàn bộ làn mobile của Đợt 1 và Đợt 2 |
| **Ước lượng** | 3 ngày công |

**Mục tiêu.** Dựng khung toàn bộ endpoint của Đợt 1 và Đợt 2 (route, DTO, decorator `@ApiOperation`/`@ApiResponse`) **trước khi** viết logic nghiệp vụ, để có tài liệu Swagger tự sinh sớm — không viết tay một file hợp đồng riêng. Từ chính tài liệu Swagger đó dựng mock server để làn mobile code ngay từ tuần 1.

**Phạm vi file (sở hữu độc quyền).**

- `backend/src/**/*.controller.ts` — khung route, DTO và decorator Swagger cho mọi endpoint Đợt 1 và Đợt 2 (thân hàm chỉ trả stub, chưa cài logic thật)
- `contracts/README.md` — hướng dẫn export Swagger JSON và chạy mock

**Nội dung bắt buộc của khung endpoint.**

- **Mọi trường tiền là DTO khai `type: 'string'` kèm `pattern: '^(0|[1-9][0-9]*)$'` qua `@ApiProperty`**, không phải `number`. Đây là điểm dễ sai nhất và cũng là điểm phải kiểm trong review.
- Chuẩn phong bì lỗi thống nhất cho toàn hệ thống, khai qua một DTO lỗi dùng chung cho `@ApiResponse`:

```json
{
  "error": {
    "code": "EXPENSE_LOCKED",
    "message": "Khoản chi đã bị khóa vì nhóm đã phát sinh thanh toán",
    "details": [{ "field": "shares[2].amount", "reason": "Tổng phần chia không bằng số tiền khoản chi" }],
    "traceId": "01JQ8Z..."
  }
}
```

- Bảng mã lỗi: mỗi mã QT-xx trong Mục 10 của đặc tả ánh xạ tới ít nhất một `error.code`. Ví dụ QT-05 tới `EXPENSE_LOCKED`, QT-17 tới `PAYMENT_REQUEST_LIMIT_EXCEEDED`, QT-19 tới `VERSION_CONFLICT`.
- Chuẩn phân trang theo con trỏ (Mục 7.11): `?limit=&cursor=`, phản hồi kèm `{ items, nextCursor, totalAmount }`.
- Header `Idempotency-Key` khai báo sẵn cho các endpoint ghi qua `@ApiHeader`, kể cả khi Đợt 1 chưa dùng tới — vì Đợt 3 sẽ cần (QT-23) và thêm sau sẽ phải sửa lại toàn bộ client.

**Endpoint phải có trong khung phiên bản đầu.** Nhóm theo module: `auth` (4 endpoint), `users` (3), `groups` (7), `expenses` (6), `balances` (2), `settlements` (7, gồm cả yêu cầu thanh toán), `ledger` (1), `friendships` (5), `labels` (4), `statistics` (4). Con số là ước lượng để định lượng công việc; số chính xác do người làm gói quyết định.

**Giao diện công khai.** Lệnh `npm run mock` khởi động backend, export Swagger JSON từ `/api-json`, rồi khởi động Prism ở cổng 4010 phục vụ đúng file đó. Làn mobile trỏ `API_BASE_URL` vào đó.

**Không thuộc gói này.** Không cài đặt logic nghiệp vụ thật (thân hàm trả stub/`501`). Không sinh mã tự động cho client (làn mobile tự quyết dùng `retrofit`/`chopper` hay viết tay ở G0-5).

**Kiểm thử bắt buộc.**

- `npm run mock` chạy được, `GET /api-json` trả về tài liệu Swagger hợp lệ
- Gọi thử 5 endpoint bất kỳ qua mock, phản hồi khớp schema

**Xong khi.**

- [ ] Mọi trường tiền là string có `pattern`, đã rà lại từng trường một
- [ ] Bảng ánh xạ QT-xx sang `error.code` đầy đủ 24 quy tắc
- [ ] `npm run mock` chạy được trên máy của cả hai người làn mobile
- [ ] Đã phổ biến cho cả nhóm quy trình đổi khung endpoint (thêm/sửa route, DTO) khi cần

---

## G0-4 · Khung chung backend

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G0-1 |
| **Chặn** | Toàn bộ module backend của Đợt 1 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Cung cấp các thành phần dùng chung để 5 người không mỗi người tự viết một kiểu xác thực, một kiểu kiểm quyền nhóm, một kiểu bọc transaction.

**Phạm vi file (sở hữu độc quyền).**

- `backend/src/common/guards/**`
- `backend/src/common/decorators/**`
- `backend/src/common/dto/**`
- `backend/src/common/database/transaction.helper.ts`
- `backend/src/queue/**` — cấu hình BullMQ và kết nối Redis
- Bổ sung vào `backend/src/common/filters/` và `backend/src/common/interceptors/` đã có sẵn trong khung base

**Giao diện công khai.**

```ts
// Chặn request không có access token hợp lệ. Bật mặc định toàn cục.
@UseGuards(JwtAuthGuard)

// Bỏ qua JwtAuthGuard cho endpoint công khai (đăng nhập, webhook)
@Public()

// Lấy người dùng hiện tại từ token
@CurrentUser() user: AuthenticatedUser

// Kiểm tra người dùng là thành viên đang hoạt động của :groupId trên đường dẫn.
// Trả 403 GROUP_ACCESS_DENIED nếu không phải. Nạp sẵn GroupMember vào request.
@UseGuards(GroupMemberGuard)

// Thắt chặt thêm: chỉ OWNER của nhóm mới qua được
@UseGuards(GroupOwnerGuard)

// Lấy tư cách thành viên đã được guard nạp sẵn, tránh truy vấn lại
@CurrentMember() member: GroupMember

// Chạy một khối trong transaction, tự rollback khi ném lỗi (Mục 9.1)
runInTransaction<T>(fn: (manager: EntityManager) => Promise<T>): Promise<T>

// DTO cơ sở cho mọi trường tiền — từ chối số thập phân trước khi chạm CSDL (QT-24)
class MoneyAmountDto { @IsMoneyString() amount: string }

// Validator dùng lại được, gọi vào isValidMoneyString của G0-2
@IsMoneyString(opts?: { allowNegative?: boolean })
```

**Quy tắc phải thực thi.** QT-24 (qua `@IsMoneyString`), và nền tảng để mọi module thực thi kiểm quyền theo nhóm — yêu cầu bảo mật ở Mục 11 ghi rõ "kiểm tra quyền theo nhóm ở **mọi** endpoint".

**Yêu cầu ghi log** (Mục 11). Interceptor log đã có sẵn trong khung base; gói này bổ sung: mã truy vấn (`traceId`) gắn vào mọi log dòng, và **danh sách trường bị che** khi ghi log — access token, refresh token, số tài khoản ngân hàng, chữ ký HMAC. Đặc tả cấm ghi các trường này vào log.

**Không thuộc gói này.** Không cài đặt logic đăng nhập (đó là G1-1). `JwtAuthGuard` chỉ xác minh chữ ký và hạn của token, còn việc cấp token là của G1-1.

**Kiểm thử bắt buộc.**

- `GroupMemberGuard` cho qua thành viên đang hoạt động, chặn người ngoài nhóm, chặn người đã rời nhóm
- `GroupOwnerGuard` chặn `MEMBER` thường
- `@IsMoneyString` từ chối `"1.5"`, `"007"`, `"-5"` khi không cho phép âm, chấp nhận `"0"` và `"100000"`
- `runInTransaction` rollback sạch khi hàm bên trong ném lỗi giữa chừng — không để lại dữ liệu rác
- Log không chứa chuỗi token khi request có header `Authorization`

**Xong khi.**

- [ ] Mọi thành phần trên có ít nhất một ca kiểm thử
- [ ] `JwtAuthGuard` bật toàn cục trong `app.module.ts`, endpoint muốn mở phải khai `@Public()` — mặc định là đóng, không phải mặc định là mở
- [ ] Đã viết một trang ngắn trong `backend/README.md` hướng dẫn 4 người còn lại dùng các decorator này

---

## G0-5 · Khung chung mobile

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G0-3 (để trỏ vào mock server) |
| **Chặn** | Toàn bộ màn hình mobile của Đợt 1 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Dựng hạ tầng ứng dụng để hai người mobile viết màn hình mà không phải tự lo chuyện token, lỗi mạng, định dạng tiền và điều hướng.

**Phạm vi file (sở hữu độc quyền).**

- `mobile/lib/core/network/**` — bổ sung vào `dio_client.dart` đã có
- `mobile/lib/core/auth/token_storage.dart`
- `mobile/lib/core/error/**`
- `mobile/lib/core/widgets/**` — thư viện widget dùng chung
- `mobile/lib/core/format/**` — định dạng tiền và ngày tháng
- `mobile/lib/core/router/app_router.dart` — chủ sở hữu; người khác thêm route phải báo trước

**Giao diện công khai.**

```dart
// Lưu token an toàn. Dùng flutter_secure_storage, không dùng SharedPreferences.
abstract class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> save({required String accessToken, required String refreshToken});
  Future<void> clear();
}

// Interceptor tự gắn Bearer token; gặp 401 thì gọi refresh một lần rồi thử lại.
// Nhiều request 401 cùng lúc chỉ kích hoạt MỘT lần refresh (chống bão refresh).
class AuthInterceptor extends Interceptor { ... }

// Chuyển phong bì lỗi của server thành lỗi có kiểu để UI hiển thị
sealed class AppFailure {}
class NetworkFailure    extends AppFailure {}   // mất mạng, timeout
class ServerFailure     extends AppFailure { final String code; final String message; }
class ValidationFailure extends AppFailure { final Map<String, String> fieldErrors; }
class AuthFailure       extends AppFailure {}   // refresh cũng hỏng, phải đăng nhập lại

// Định dạng tiền để hiển thị: "100000" -> "100.000 đ". KHÔNG dùng để tính toán.
String formatVndForDisplay(String moneyString);

// Widget dùng chung
class MoneyText extends StatelessWidget { ... }        // hiển thị tiền, tô màu theo dấu
class AsyncValueView<T> extends StatelessWidget { ... } // bọc loading/error/data một chỗ
class AppErrorView extends StatelessWidget { ... }      // hiển thị AppFailure kèm nút thử lại
class EmptyStateView extends StatelessWidget { ... }
```

**Quyết định phải chốt trong gói này.** Cách sinh tầng gọi API: viết tay bằng Dio, hay sinh tự động từ Swagger JSON xuất ra ở `/api-json`. Sinh tự động tốn công dựng lần đầu nhưng bảo đảm khớp khung endpoint hiện có. Chốt xong ghi vào `mobile/README.md`.

**Không thuộc gói này.** Không viết màn hình nghiệp vụ nào. Không viết logic đăng nhập (đó là G1-9, gói này chỉ cung cấp `TokenStorage` và `AuthInterceptor`).

**Kiểm thử bắt buộc.**

- `AuthInterceptor`: gặp 401 thì gọi refresh rồi thử lại request gốc; refresh hỏng thì phát `AuthFailure`
- Ba request 401 đồng thời chỉ kích hoạt **một** lần gọi refresh
- `formatVndForDisplay` với `"0"`, `"1000"`, `"9007199254740993"` — số cuối chứng minh không đi qua `double`
- Widget test cho `MoneyText` và `AsyncValueView`

**Xong khi.**

- [ ] Ứng dụng chạy được trên mock server ở cổng 4010, không cần backend thật
- [ ] Token lưu bằng `flutter_secure_storage`, đã kiểm trên thiết bị Android thật
- [ ] `flutter analyze` sạch
- [ ] Đã có trang hướng dẫn ngắn trong `mobile/README.md` cho người mobile còn lại

---

## G0-6 · CI, dữ liệu seed và quy ước làm việc

| | |
|---|---|
| **Làn** | Kiểm thử và Tài liệu |
| **Phụ thuộc** | Không |
| **Chặn** | Không chặn ai, nhưng phải xong trước pull request đầu tiên của Đợt 1 |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Dựng đường ray để 5 người đi song song mà không đâm nhau: CI chạy tự động, dữ liệu demo dựng lại được bằng một lệnh, quy ước nhánh và commit được viết ra thay vì truyền miệng.

**Phạm vi file (sở hữu độc quyền).**

- `.github/workflows/**`
- `backend/src/database/seeds/**`
- `CONTRIBUTING.md`
- `.github/pull_request_template.md`

**Nội dung CI.** Một workflow chạy trên mọi pull request:

1. Dựng PostgreSQL và Redis bằng service container
2. `npm ci` rồi `npm run lint` rồi `npm run migration:run` rồi `npm test` rồi `npm run test:e2e` cho backend
3. `flutter analyze` rồi `flutter test` cho mobile

CI đỏ thì không merge. Đây là quy tắc, không phải khuyến nghị.

**Nội dung seed.** Lệnh `npm run seed` dựng lại từ cơ sở dữ liệu rỗng:

- 6 tài khoản demo có mật khẩu, phục vụ đường đăng nhập demo ở Mục 7.1 (giảng viên tự thử được, không phụ thuộc mạng có vào được Google hay không)
- Một nhóm du lịch 4 người với 6 khoản chi đủ 4 kiểu chia — chính là kịch bản demo số 1 ở Mục 13
- Một nhóm ở trọ 3 người có quy tắc chi tiêu định kỳ — kịch bản demo số 2
- Một nhóm đã cân bằng công nợ, sẵn sàng để demo lưu trữ ở Đợt 4

Seed phải **chạy lại được nhiều lần** (xóa sạch rồi dựng lại), vì cả nhóm sẽ chạy nó hàng chục lần.

**Nội dung `CONTRIBUTING.md`.** Chép Mục 8 của [tài liệu tổng quan](2026-09-02-phan-cong-tong-quan.md), cộng thêm: cách chạy dự án lần đầu, cách xin đổi lược đồ, danh sách file dùng chung phải báo trước khi sửa.

**Không thuộc gói này.** Không dựng CD, không dựng môi trường staging. Đồ án chạy trên máy cá nhân.

**Xong khi.**

- [ ] CI chạy xanh trên một pull request thử nghiệm
- [ ] `npm run seed` chạy được hai lần liên tiếp mà không lỗi
- [ ] Mẫu pull request có ô đánh dấu cho: mã QT đã thực thi, ca kiểm thử đã thêm, thay đổi hợp đồng API
- [ ] Cả 5 người đã chạy được dự án trên máy mình

---

## Cổng nghiệm thu Đợt 0

Đợt 0 đóng khi **cả sáu** điều kiện sau đúng. Không đủ thì không mở Đợt 1 — vì mọi thứ ở Đợt 1 đều dựa trên đây.

- [ ] Migration chạy được hai chiều trên máy sạch, cả nhóm đã xem và đồng ý lược đồ
- [ ] Nhân tính tiền xanh ở cả hai ngôn ngữ trên cùng bộ fixture vàng, gồm cả property test 1.000 nhóm
- [ ] Mock server chạy được, làn mobile đã dựng ít nhất một màn hình thật trên đó
- [ ] `JwtAuthGuard` và `GroupMemberGuard` đã có test và đã bật mặc định
- [ ] CI xanh, `npm run seed` chạy được lặp lại
- [ ] Đã họp một buổi để cả 5 người thống nhất: ai giữ migration, ai giữ hợp đồng API, và bảng gán gói cho Đợt 1
