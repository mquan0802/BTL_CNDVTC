# G1-6 · Thanh toán thủ công, khóa khoản chi và yêu cầu thanh toán — Thiết kế

**Ngày:** 2026-10-02 · **Làn:** Backend · **Nguồn:** `docs/superpowers/plans/2026-09-02-dot-1-xuong-song-cong-no.md` (G1-6), Mục 7.4–7.5 của đặc tả `2026-09-01-quan-ly-chi-tieu-nhom-design.md`.

**Quy tắc phải thực thi:** QT-05, QT-13, QT-17, QT-18.

## 1. Phạm vi

Module mới `backend/src/modules/settlements/**`: ghi nhận thanh toán bằng đường thủ công hai bước, **yêu cầu thanh toán** của chủ nợ, khóa toàn bộ khoản chi `ACTIVE` khi thanh toán hoàn tất, và hàm `completeSettlement` để G3-2 (webhook) tái dùng.

Ngoài phạm vi: cổng thanh toán giả (G3-1), nhận webhook (G3-2), sinh mã QR, thông báo đẩy/email (repo chưa có module thông báo), tiêu đề các sự kiện mới trong `ledger_tab` của mobile (G1-10/G1-12).

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | Transaction dùng `@Transactional()` (typeorm-transactional), **không** truyền `EntityManager` | Đúng pattern `groups.service`; không phải sửa chữ ký `lockAllActiveExpenses`. Lệch plan ở chữ ký hàm. |
| 2 | Trả tiền cho một yêu cầu = chuyển tiếp **trên chính dòng đó** (`mark-paid`), không tạo dòng mới | QT-18 luôn đúng, không có yêu cầu "mồ côi". |
| 3 | Thanh toán thủ công **không bắt buộc** gắn với yêu cầu của chủ nợ | Đúng Mục 7.5 và Mục 6.5 (người nợ tự trả từ gợi ý). |
| 4 | Giới hạn `amount ≤ maxPayableAmount` áp cho **cả** `manual` lẫn `requests` | Giữ bất biến "thanh toán không sinh nghĩa vụ" (Mục 6.2). |
| 5 | Mỗi bước có loại sự kiện nhật ký riêng | UI nhật ký dựng được tiêu đề cho từng sự kiện. |
| 6 | Ghi nhật ký **sau commit**, lỗi nhật ký không ảnh hưởng nghiệp vụ | Một câu lệnh lỗi trong transaction Postgres làm hỏng cả transaction; ghi sau commit tránh được. Đánh đổi: có thể mất sự kiện nhật ký (xem mục hoãn ở Mục 10). |
| 7 | Người nhận có cả `confirm` và `decline` ở `AWAITING_CONFIRMATION` | Mục 7.5: đường lui chống báo sai. |
| 8 | Kiểm thử tích hợp chạy trên Postgres thật trong container dùng một lần | Chứng minh được rollback, khóa dòng và index QT-18. |

## 3. Trạng thái và chuyển tiếp

Bảng `settlements` và migration đã có (`1757700012000`). Thêm `SettlementEntity` đầy đủ, song song với `SettlementBalanceViewEntity` của module balances (cùng map vào bảng `settlements`; schema đi bằng migration, không dùng `synchronize`). Không sửa module balances. Gộp hai entity là dọn dẹp để sau.

**Sửa schema có từ trước (phát hiện khi triển khai).** Cột `status` của migration `1757700012000` là `varchar(20)`, nhưng chính `CHECK` constraint của migration đó cho phép `'AWAITING_CONFIRMATION'` (21 ký tự) — không bao giờ lưu được, bất kể G1-6 hay bất kỳ ai dùng bảng này. Chỉ lộ ra khi chạy kiểm thử tích hợp trên Postgres thật (unit test mock repository nên không chạm tầng DB). Thêm migration `1757700023000-WidenSettlementsStatus` nới cột lên `varchar(30)`.

| Từ | Hành động | Ai được làm | Sang |
|---|---|---|---|
| (mới) | `manual` | người trả = chính mình | `AWAITING_CONFIRMATION` |
| (mới) | `requests` | chủ nợ = người nhận = chính mình | `PENDING` |
| `PENDING` | `mark-paid` | người trả (người bị yêu cầu) | `AWAITING_CONFIRMATION` |
| `PENDING` | `decline` | người trả | `REJECTED` |
| `AWAITING_CONFIRMATION` | `decline` | người nhận | `REJECTED` |
| `PENDING` / `AWAITING_CONFIRMATION` | `cancel` | người tạo (`created_by_member_id`) | `CANCELLED` |
| `AWAITING_CONFIRMATION` | `confirm` | người nhận | `COMPLETED` |
| `PENDING` / `AWAITING_CONFIRMATION` | `completeSettlement` | hệ thống (webhook G3-2) | `COMPLETED` |

`COMPLETED`, `REJECTED`, `CANCELLED` là trạng thái cuối. Chỉ `COMPLETED` ảnh hưởng số dư (`BalancesService` chỉ đọc các dòng này).

`payment_method` của yêu cầu mới tạo là `MANUAL` (cột `NOT NULL`, lúc tạo chưa biết đường trả); G3-1 đổi thành `GATEWAY` khi tạo `payment_intent`.

## 4. Endpoint và phân quyền

| Endpoint | Ghi chú |
|---|---|
| `POST /groups/:id/settlements/manual` `{toMemberId, amount}` | dùng `GroupMembershipGuard` |
| `POST /groups/:id/settlements/requests` `{toMemberId, amount}` | `toMemberId` là người nợ; dùng `GroupMembershipGuard` |
| `POST /settlements/:id/mark-paid` | **mới so với plan**; không có body, số tiền lấy từ yêu cầu |
| `POST /settlements/:id/confirm` · `decline` · `cancel` | theo bảng Mục 3 |
| `GET /groups/:id/settlements?status=` · `GET /settlements/:id` | thành viên đang hoạt động của nhóm |

**Phân quyền cho route `/settlements/:id`.** Không có `groupId` trong path nên không dùng được `GroupMembershipGuard`. Service nạp dòng thanh toán, kiểm người gọi là thành viên đang hoạt động của `settlement.groupId`, rồi so khớp với `payer`/`payee`/`createdBy` theo `settlement-rules.ts`. Người ngoài nhóm nhận **404** (không lộ sự tồn tại); thành viên nhóm nhưng không phải người liên quan nhận **403**.

Mọi lệnh ghi gọi `GroupsService.assertGroupWritable` (nhóm đã lưu trữ thì chỉ đọc).

**Mã lỗi** (`settlement-error-code.constant.ts`): `INVALID_TRANSITION` (409), `PENDING_REQUEST_EXISTS` (409), `AMOUNT_EXCEEDS_LIMIT` (400), `INVALID_SETTLEMENT_AMOUNT` (400, số tiền không dương), `INVALID_COUNTERPARTY` (400, đối phương là chính mình hoặc không phải thành viên đang hoạt động); không phải người liên quan nhận 403.

## 5. Kiểm số tiền (tầng service)

```
maxPayableAmount(payerBalance, payeeBalance) =
  min( payerBalance < 0 ? -payerBalance : 0 ,
       payeeBalance > 0 ?  payeeBalance : 0 )
```

- Áp cho `manual` và `requests`, kiểm **một lần lúc tạo**; số dư lấy trực tiếp từ `BalancesService.getBalances`, không khóa. Không kiểm lại lúc tiền về (QT-17: tiền đã đến thật).
- `amount` phải là chuỗi tiền dương, dùng lại bộ kiểm của DTO `expenses`.
- QT-18 kiểm hai lớp: kiểm trước trong service để báo lỗi rõ, và bắt lỗi `23505` từ index `UQ_settlements_pending_pair` để chặn cả khi hai request chạy đua.
- Mọi chuyển trạng thái khóa dòng `pessimistic_write` (giống `lockExpenseForWrite`), để hai thao tác đồng thời chỉ một cái thành công.

Ví dụ kiểm thử lấy từ Mục 7.5: (0,0) → 0; A `+100.000`, B `−50.000` → 50.000; A `+30.000`, B `−50.000` → 30.000.

## 6. `completeSettlement`

```ts
@Transactional()
completeSettlement(settlementId: string, actualAmount: MoneyString, actorUserId: string): Promise<Settlement>
```

`actorUserId` là **tham số thêm so với plan**, vì dòng nhật ký `SETTLEMENT_CONFIRMED` cần biết ai là người thực hiện. Khoá khoản chi KHÔNG ghi nhật ký riêng từng khoản (nhóm lớn sẽ bắn hàng nghìn lần ghi nền tranh connection pool) — số khoản bị khoá nằm trong `afterData.lockedExpenseCount` của đúng một dòng đó. Đường `confirm` truyền userId của người nhận; webhook (G3-2) truyền userId của người trả.

Các bước trong một transaction:

1. Khóa dòng settlement (`pessimistic_write`).
2. Kiểm trạng thái ∈ {`PENDING`, `AWAITING_CONFIRMATION`}, ngược lại ném `INVALID_TRANSITION`. Chống webhook lặp là việc của `idempotency_key` bên G3-2.
3. `actualAmount` phải dương. Ghi đè cột `amount` bằng số thực nhận (QT-13); số dự kiến lưu vào `before_data` của nhật ký. Không kiểm lại QT-17.
4. Đặt `status = COMPLETED`, `confirmedAt = now`.
5. `expensesService.lockAllActiveExpenses(groupId, actorUserId)`.
6. Ghi nhật ký `SETTLEMENT_CONFIRMED`.

Lỗi ở bước nào thì cả transaction rollback; khoản chi không bị khóa nửa vời.

`confirm` là method `@Transactional()` riêng: khóa dòng, kiểm quyền người nhận và trạng thái `AWAITING_CONFIRMATION`, rồi gọi `completeSettlement(id, settlement.amount, me.userId)` trong cùng transaction.

## 7. Nhật ký (ledger)

Thêm `LedgerService.appendAfterCommit(payload)`: nếu đang trong transaction thì xếp ghi nhật ký vào `runOnTransactionCommit` (chạy sau commit, qua `appendSafe`, lỗi chỉ `logger.error`); nếu không thì ghi ngay bằng `appendSafe`. Đường lui bắt buộc vì `runOnTransactionCommit` ném lỗi khi gọi ngoài `@Transactional()`.

| Bước | Sự kiện |
|---|---|
| `manual` | `SETTLEMENT_CREATED` (có sẵn) |
| tạo yêu cầu / mở màn QR | *(không ghi — chưa có tiền nào đi; thông tin tạo nằm ở bảng `settlements`)* |
| `mark-paid` | `SETTLEMENT_MARKED_PAID` (mới) |
| `confirm` / hoàn tất | `SETTLEMENT_CONFIRMED` (có sẵn) |
| `decline` | `SETTLEMENT_DECLINED` (mới) |
| `cancel` | `SETTLEMENT_CANCELLED` (mới) |

Thêm `LedgerTargetType.SETTLEMENT = 'settlement'`. Cột `action` là `varchar(50)` không có CHECK nên không cần migration.

**Đổi cả 4 lời gọi `ledgerService.append` trong `ExpensesService`** (tạo, sửa, xóa, khóa) thành `appendAfterCommit`, để không thao tác nào của khoản chi hay thanh toán phụ thuộc việc ghi nhật ký thành công.

## 8. Cấu trúc file

```
backend/src/modules/settlements/
  settlements.module.ts
  settlements.controller.ts      # 1 controller, đường dẫn đầy đủ cho cả /groups/:id/... và /settlements/:id/...
  settlements.service.ts
  settlement-rules.ts            # hàm thuần: bảng chuyển trạng thái, quyền, maxPayableAmount
  settlement-rules.spec.ts
  settlements.service.spec.ts
  settlements.integration.spec.ts
  entities/settlement.entity.ts
  dto/  create-settlement.dto.ts · list-settlements-query.dto.ts · settlement-response.dto.ts
  constants/settlement-error-code.constant.ts
```

- Module import `GroupsModule`, `BalancesModule`, `ExpensesModule`, `LedgerModule`; đăng ký vào `app.module.ts`.
- Một DTO tạo dùng chung `{toMemberId, amount}` cho cả `manual` và `requests`.
- `SettlementResponseDto`: `id, groupId, payerMemberId, payeeMemberId, amount, paymentMethod, status, createdByMemberId, confirmedAt, createdAt`.
- Mọi endpoint mới có `@SwaggerDoc` như các module hiện có.

**Thay đổi ngoài `settlements/**`** (cần báo G1-4 và G1-7 khi gộp, vì plan giao quyền sở hữu độc quyền): module ledger (`appendAfterCommit`, 4 giá trị enum, `LedgerTargetType.SETTLEMENT`) và `ExpensesService` (4 lời gọi nhật ký). Cộng `docker-compose.yml` và `package.json`/jest config cho hạ tầng test.

## 9. Kiểm thử

**Unit test (mock):**
- `settlement-rules`: bảng chuyển trạng thái đầy đủ, `maxPayableAmount` theo ba ca ở Mục 5.
- Service: yêu cầu khi hai số dư bằng 0 bị từ chối; vượt `min` bị từ chối; yêu cầu thứ hai cùng cặp bị từ chối (cả kiểm trước lẫn lỗi `23505`); người thứ ba bấm `confirm` nhận 403; phân quyền `decline`/`cancel`; `completeSettlement` nhận cả `PENDING` lẫn `AWAITING_CONFIRMATION` và ghi đè `amount` (QT-13); gọi đúng `lock: pessimistic_write`.
- `LedgerService.appendAfterCommit`: trong transaction thì hoãn đến sau commit; ngoài transaction thì ghi ngay; `append` lỗi thì không ném ra ngoài.

**Kiểm thử tích hợp (`settlements.integration.spec.ts`, Postgres thật):**
- Sửa khoản chi `LOCKED` bị từ chối.
- Hoàn tất khóa **mọi** khoản chi `ACTIVE` của nhóm và không đụng khoản chi của nhóm khác.
- Khoản chi tạo **sau** thanh toán vẫn `ACTIVE`.
- Ép lỗi giữa chừng: settlement giữ nguyên trạng thái, khoản chi vẫn `ACTIVE` (rollback sạch).
- Hai yêu cầu `PENDING` cùng cặp bị index `UQ_settlements_pending_pair` chặn bằng `23505` (QT-18 tầng DB).
- Hai `confirm` đồng thời: chỉ một cái thành công.

**Hạ tầng test.** Thêm service `postgres_test` vào `docker-compose.yml` với `profiles: ['test']`, image `postgres:17-alpine`, cổng 5433, database `group_expense_test`, `tmpfs` thay volume (dữ liệu mất khi dừng). Hai script: `test:db:up` (`docker-compose --profile test up -d --wait postgres_test` — dùng binary `docker-compose`, không phải plugin con `docker compose`, vì môi trường triển khai không đăng ký plugin đó cho CLI `docker`; cùng Compose v2) và `test:integration` (jest với config riêng, chạy `*.integration.spec.ts`, `globalSetup` chạy migration thật). `npm test` thường loại các file này nên không cần Docker. Test tích hợp chỉ đọc biến `TEST_DB_*` (mặc định trỏ container 5433), không bao giờ đọc `DB_*` của app.

**Kết quả kiểm chứng test bằng đột biến.** Bỏ `lockAllActiveExpenses` khỏi `completeSettlement` → 5/9 test tích hợp fail (đúng kỳ vọng, nhạy hơn dự đoán ban đầu). Bỏ `lock: pessimistic_write` ở `loadForWrite` → vẫn pass 9/9 cả 3 lần chạy: Postgres loopback cục bộ trả lời dưới 1ms nên hai lệnh `confirm()` trong cùng 1 process Node vẫn tự nhiên đủ tuần tự. Ca test "hai confirm đồng thời" vì vậy **không chứng minh được** khóa dòng là cần thiết bằng cách này (đã ghi chú thẳng trong test) — khóa dòng vẫn đúng và cần thiết cho concurrency thật (nhiều client qua mạng thật), chỉ là kỹ thuật kiểm chứng này không đủ nhạy ở độ trễ cực thấp của môi trường test.

## 10. Xong khi

- [x] Tám ca kiểm thử bắt buộc của plan xanh (unit + tích hợp), cộng hai ca QT-18 tầng DB và đồng thời.
- [x] `completeSettlement(id, actualAmount, actorUserId)` sẵn sàng cho G3-2, chạy được trong transaction của người gọi.
- [x] Giới hạn `maxPayableAmount` và QT-18 được kiểm ở tầng service, không chỉ ở DTO.
- [x] Mọi bước của settlements và 4 lời gọi của `ExpensesService` đi qua `appendAfterCommit`.
- [x] Đã cập nhật decorator Swagger cho endpoint mới (xác nhận cả 8 endpoint có mặt qua `/api/v1/docs-json` khi chạy thật).
- [x] Mục "Cache số dư được vô hiệu" của plan gốc **bị bỏ**: `BalancesService` tính lại mỗi lần gọi, chưa có cache nào để vô hiệu.
- [ ] **Hoãn lại, không làm ở G1-6:** triển khai queue có retry cho việc ghi nhật ký. Lý do: `appendAfterCommit` hiện không retry, nhật ký lỗi hoặc process chết ngay sau commit thì mất sự kiện. Chỉ cần thay thân của một hàm khi làm sau nên chưa làm không tạo nợ kỹ thuật.
