# Đồng thuận khoản chi — kế hoạch triển khai

> **Cho người thực thi:** dùng `superpowers:executing-plans` (thực thi ngay trong phiên). Mỗi bước có ô `- [ ]` để đánh dấu.
> **Commit:** KHÔNG tự commit. Cuối mỗi task: dừng, tóm tắt thay đổi, hỏi người dùng có commit không.

**Mục tiêu:** Khoản chi mới (hoặc vừa sửa tiền/chia/người trả) chỉ tính vào số dư, số nợ và thanh toán sau khi mọi người liên quan đồng thuận; ai không đồng thuận phải ghi lý do.

**Kiến trúc:** Thêm 2 giá trị `PENDING_APPROVAL`, `REJECTED` vào `expenses.status` + bảng `expense_approvals`. Mọi truy vấn số dư đã lọc `status IN ('ACTIVE','LOCKED')` nên tự loại khoản chưa duyệt; chỉ sửa các chỗ lọc `!= 'DELETED'`. Duyệt/từ chối cập nhật dòng `expenses` (tăng `revision`, không tăng `version`) để mobile nhận qua `/changes`.

**Công nghệ:** NestJS 11 + TypeORM 0.3 + Postgres (Neon), Jest; Flutter + Riverpod 3 + Hive.

**Spec:** `docs/superpowers/specs/2026-12-11-dong-thuan-khoan-chi-design.md`

## Ràng buộc chung

- Mọi chữ hiển thị và comment: tiếng Việt có dấu.
- Người cần đồng thuận = thành viên có phần chia `> 0` ∪ người trả (ĐT-01). Người tạo được ghi sẵn `APPROVED` (ĐT-02).
- Lý do từ chối: bắt buộc, cắt khoảng trắng, 1–500 ký tự.
- Duyệt/từ chối **không** tăng `expenses.version`, **có** cập nhật `updated_at` (trigger tăng `revision`).
- Integration test chạy trên Neon = production; global-setup tự chạy migration. **Hỏi người dùng trước khi chạy `npm run test:integration`**; sau test hỏi có revert migration không (`npm run migration:revert`).
- Test mobile: `flutter test -j 1` (chạy song song bị treo).
- Sửa file bằng script trên Windows: giữ nguyên kiểu xuống dòng gốc (LF/CRLF) của file.

## Bản đồ file

| File | Việc |
|---|---|
| `backend/src/modules/expenses/approval-rules.ts` (mới) | Hàm thuần: `requiredApprovers`, `initialDecisions`, `deriveStatus` |
| `backend/src/modules/expenses/approval-rules.spec.ts` (mới) | Unit test hàm thuần |
| `backend/src/database/migrations/1757700066000-AddExpenseApprovals.ts` (mới) | CHECK mới + bảng `expense_approvals` |
| `backend/src/modules/expenses/entities/expense-approval.entity.ts` (mới) | Entity |
| `backend/src/modules/expenses/entities/expense.entity.ts` | `ExpenseStatus` thêm 2 giá trị |
| `backend/src/modules/expenses/expenses.service.ts` | Tạo/sửa sinh đồng thuận; `decideExpense`; response kèm `approvals`; thông báo |
| `backend/src/modules/expenses/expenses.controller.ts` | `POST expenses/:id/approve`, `POST expenses/:id/reject` |
| `backend/src/modules/expenses/dto/expense.dto.ts` | `ExpenseApprovalResponseDto`, `RejectExpenseDto`, `approvals` trong response |
| `backend/src/modules/expenses/constants/expense-error-code.constant.ts` | `EXPENSE_NOT_PENDING`, `NOT_APPROVER` |
| `backend/src/modules/expenses/expenses.module.ts` | Đăng ký entity |
| `backend/src/modules/ledger/enums/ledger-entry-type.enum.ts` | `EXPENSE_APPROVED`, `EXPENSE_REJECTED` |
| `backend/src/modules/notifications/constants/notification-type.constant.ts` (+ spec) | 2 loại mới |
| `backend/src/modules/sync/sync.service.ts`, `sync/dto/changes-response.dto.ts` | `approvals` trong `/changes` |
| `backend/src/modules/statistics/statistics.service.ts` | Chỉ `ACTIVE|LOCKED` |
| `backend/src/modules/expenses/search/dto/search-expenses-query.dto.ts` | Lọc được 2 trạng thái mới |
| `backend/src/modules/hidden-groups/hidden-groups.service.ts`, `hidden-groups/dto/*.ts` | Hiện khoản chờ + trả `status` |
| `backend/src/modules/balances/balances.service.ts` | ĐT-09 |
| `backend/src/test-support/integration-module.ts` | Entity, `seedExpense` tự duyệt, `purgeSeeded` |
| `backend/src/modules/expenses/expense-approval.integration.spec.ts` (mới) | Luồng đầy đủ |
| `mobile/lib/features/expenses/data/expenses_service.dart` | `ExpenseApproval`, `approvals`, API duyệt/từ chối |
| `mobile/lib/features/expenses/domain/expense_approval.dart` (mới) | `approvalStatusFor`, `canDecide`, `awaitsMyDecision` |
| `mobile/lib/core/offline/queue/outbox_store.dart` | `_normalize` giữ `status` của preview |
| `mobile/lib/features/expenses/domain/expense_diff.dart` | `previewForUpdate` tính lại trạng thái |
| `mobile/lib/features/expenses/presentation/create_expense_screen.dart` | Truyền trạng thái vào preview |
| `mobile/lib/core/offline/sync/outbox_sender.dart` | Chép `approvals` |
| `mobile/lib/core/offline/cache/expense_filter.dart` | `sumAmounts` chỉ cộng `ACTIVE|LOCKED` |
| `mobile/lib/features/expenses/presentation/expense_detail_sheet.dart` | Danh sách đồng thuận + nút + hộp thoại lý do |
| `mobile/lib/features/groups/presentation/group_detail_screen.dart` | Nhãn dòng + banner |
| `mobile/lib/features/debt_book/...` | Nhãn trạng thái ở Chi riêng |
| `mobile/lib/features/notifications/domain/notification_models.dart`, `groups/presentation/ledger_tab.dart` | Nhãn mới |

---

### Task 1: Quy tắc đồng thuận (hàm thuần, backend)

**Files:**
- Create: `backend/src/modules/expenses/approval-rules.ts`
- Test: `backend/src/modules/expenses/approval-rules.spec.ts`

**Interfaces — Produces:**
- `type ApprovalDecision = 'PENDING' | 'APPROVED' | 'REJECTED'`
- `type ApprovalStatus = 'ACTIVE' | 'PENDING_APPROVAL' | 'REJECTED'`
- `requiredApprovers(shares: Record<string, MoneyString>, payerMemberId: string): string[]`
- `initialDecisions(approvers: string[], creatorMemberId: string | null): Record<string, ApprovalDecision>`
- `deriveStatus(decisions: ApprovalDecision[]): ApprovalStatus`

- [ ] **Bước 1: Viết test hỏng**

```ts
// backend/src/modules/expenses/approval-rules.spec.ts
import { deriveStatus, initialDecisions, requiredApprovers } from './approval-rules';

describe('quy tắc đồng thuận khoản chi', () => {
  it('ĐT-01: người chịu phần > 0 và người trả, không trùng', () => {
    expect(requiredApprovers({ a: '50', b: '50' }, 'a').sort()).toEqual(['a', 'b']);
    expect(requiredApprovers({ b: '50', c: '50' }, 'a').sort()).toEqual(['a', 'b', 'c']);
  });

  it('ĐT-01: phần chia 0đ không cần đồng thuận', () => {
    expect(requiredApprovers({ a: '100', b: '0' }, 'a')).toEqual(['a']);
  });

  it('ĐT-02: người tạo đồng thuận sẵn, người khác chờ', () => {
    expect(initialDecisions(['a', 'b'], 'a')).toEqual({ a: 'APPROVED', b: 'PENDING' });
    expect(initialDecisions(['a', 'b'], null)).toEqual({ a: 'PENDING', b: 'PENDING' });
  });

  it('ĐT-05: có người từ chối → REJECTED; còn người chờ → PENDING_APPROVAL; đủ → ACTIVE', () => {
    expect(deriveStatus(['APPROVED', 'REJECTED', 'PENDING'])).toBe('REJECTED');
    expect(deriveStatus(['APPROVED', 'PENDING'])).toBe('PENDING_APPROVAL');
    expect(deriveStatus(['APPROVED', 'APPROVED'])).toBe('ACTIVE');
  });

  it('ĐT-02: chỉ người tạo cần đồng thuận → ACTIVE ngay', () => {
    const decisions = initialDecisions(requiredApprovers({ a: '100' }, 'a'), 'a');
    expect(deriveStatus(Object.values(decisions))).toBe('ACTIVE');
  });
});
```

- [ ] **Bước 2: Chạy, thấy hỏng**

Chạy (trong `backend/`): `npx jest src/modules/expenses/approval-rules.spec.ts`
Mong đợi: FAIL, `Cannot find module './approval-rules'`.

- [ ] **Bước 3: Cài đặt**

```ts
// backend/src/modules/expenses/approval-rules.ts
import { MoneyString, parseMoney } from 'src/common/money';

export type ApprovalDecision = 'PENDING' | 'APPROVED' | 'REJECTED';
export type ApprovalStatus = 'ACTIVE' | 'PENDING_APPROVAL' | 'REJECTED';

/** ĐT-01: người chịu phần lớn hơn 0 và người trả — mỗi người một lần. */
export function requiredApprovers(shares: Record<string, MoneyString>, payerMemberId: string): string[] {
  const sharers = Object.entries(shares)
    .filter(([, amount]) => parseMoney(amount) > 0n)
    .map(([memberId]) => memberId);
  return [...new Set([payerMemberId, ...sharers])];
}

/** ĐT-02: người tạo (nếu nằm trong danh sách) coi như đã đồng thuận. */
export function initialDecisions(
  approvers: string[],
  creatorMemberId: string | null
): Record<string, ApprovalDecision> {
  return Object.fromEntries(approvers.map((id) => [id, id === creatorMemberId ? 'APPROVED' : 'PENDING']));
}

/** ĐT-05: một người từ chối là trả về người tạo; đủ đồng thuận mới tính vào số dư. */
export function deriveStatus(decisions: ApprovalDecision[]): ApprovalStatus {
  if (decisions.includes('REJECTED')) return 'REJECTED';
  if (decisions.includes('PENDING')) return 'PENDING_APPROVAL';
  return 'ACTIVE';
}
```

- [ ] **Bước 4: Chạy lại, thấy qua** — cùng lệnh, mong đợi PASS 5 test.
- [ ] **Bước 5: Dừng, tóm tắt, hỏi người dùng có commit không** (gợi ý: `feat(expenses): quy tắc đồng thuận khoản chi`).

---

### Task 2: Migration, entity, đăng ký và hỗ trợ test

**Files:**
- Create: `backend/src/database/migrations/1757700066000-AddExpenseApprovals.ts`
- Create: `backend/src/modules/expenses/entities/expense-approval.entity.ts`
- Modify: `backend/src/modules/expenses/entities/expense.entity.ts:4`
- Modify: `backend/src/modules/expenses/expenses.module.ts`
- Modify: `backend/src/test-support/integration-module.ts` (`ENTITIES`, `createIntegrationModule`, `seedExpense`, `purgeSeeded`)
- Modify: `docs/superpowers/specs/schema.md` §4.10 (thêm 2 trạng thái) + mục mới `expense_approvals`

**Interfaces — Produces:**
- `ExpenseStatus = 'ACTIVE' | 'LOCKED' | 'DELETED' | 'PENDING_APPROVAL' | 'REJECTED'`
- `ExpenseApprovalEntity { id; expenseId; groupMemberId; decision: ApprovalDecision; reason: string | null; decidedAt: Date | null; createdAt }`
- `approveAllForTest(ds: DataSource, expenseId: string): Promise<void>` (test-support)
- `seedExpense(...)` giữ nguyên chữ ký, khoản chi trả về đã `ACTIVE`.

- [ ] **Bước 1: Migration**

```ts
// backend/src/database/migrations/1757700066000-AddExpenseApprovals.ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Đồng thuận khoản chi (spec 2026-12-11): khoản chi mới chờ mọi người liên quan đồng thuận rồi mới tính vào
 * số dư. Hai trạng thái mới nằm ngoài `IN ('ACTIVE','LOCKED')` nên mọi truy vấn số dư tự loại chúng.
 * Khoản chi cũ giữ nguyên trạng thái, không sinh dòng đồng thuận (ĐT-12).
 */
export class AddExpenseApprovals1757700066000 implements MigrationInterface {
  name = 'AddExpenseApprovals1757700066000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "expenses" DROP CONSTRAINT "CHK_expenses_status"`);
    await queryRunner.query(`
      ALTER TABLE "expenses" ADD CONSTRAINT "CHK_expenses_status"
        CHECK ("status" IN ('ACTIVE', 'LOCKED', 'DELETED', 'PENDING_APPROVAL', 'REJECTED'))
    `);
    await queryRunner.query(`
      CREATE TABLE "expense_approvals" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "expense_id" uuid NOT NULL,
        "group_member_id" uuid NOT NULL,
        "decision" varchar(10) NOT NULL DEFAULT 'PENDING',
        "reason" varchar(500),
        "decided_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_expense_approvals" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_expense_approvals_expense_member" UNIQUE ("expense_id", "group_member_id"),
        CONSTRAINT "CHK_expense_approvals_decision" CHECK ("decision" IN ('PENDING', 'APPROVED', 'REJECTED')),
        CONSTRAINT "CHK_expense_approvals_reason" CHECK ("decision" <> 'REJECTED' OR "reason" IS NOT NULL),
        CONSTRAINT "FK_expense_approvals_expense" FOREIGN KEY ("expense_id")
          REFERENCES "expenses" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_expense_approvals_group_member" FOREIGN KEY ("group_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_expense_approvals_group_member_id" ON "expense_approvals" ("group_member_id")`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "expense_approvals"`);
    // Khoản chưa duyệt chưa từng tính vào số dư — coi như đã xoá để không lén vào số dư sau khi revert.
    await queryRunner.query(
      `UPDATE "expenses" SET "status" = 'DELETED' WHERE "status" IN ('PENDING_APPROVAL', 'REJECTED')`
    );
    await queryRunner.query(`ALTER TABLE "expenses" DROP CONSTRAINT "CHK_expenses_status"`);
    await queryRunner.query(`
      ALTER TABLE "expenses" ADD CONSTRAINT "CHK_expenses_status"
        CHECK ("status" IN ('ACTIVE', 'LOCKED', 'DELETED'))
    `);
  }
}
```

- [ ] **Bước 2: Entity**

```ts
// backend/src/modules/expenses/entities/expense-approval.entity.ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import type { ApprovalDecision } from '../approval-rules';

/** Một người cần đồng thuận một khoản chi (ĐT-01). */
@Entity('expense_approvals')
export class ExpenseApprovalEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'expense_id', type: 'uuid' })
  expenseId: string;

  @Column({ name: 'group_member_id', type: 'uuid' })
  groupMemberId: string;

  @Column({ type: 'varchar', length: 10, default: 'PENDING' })
  decision: ApprovalDecision;

  @Column({ type: 'varchar', length: 500, nullable: true })
  reason: string | null;

  @Column({ name: 'decided_at', type: 'timestamptz', nullable: true })
  decidedAt: Date | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
```

Trong `expense.entity.ts:4`:

```ts
export type ExpenseStatus = 'ACTIVE' | 'LOCKED' | 'DELETED' | 'PENDING_APPROVAL' | 'REJECTED';
```

- [ ] **Bước 3: Đăng ký entity**

`expenses.module.ts`: thêm `import { ExpenseApprovalEntity } from './entities/expense-approval.entity';` và đưa vào `TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity, ExpenseApprovalEntity, ExpenseCategoryEntity, IdempotencyKeyEntity])`.

Kiểm có cấu hình entity tập trung nào khác cần thêm không:
Chạy: `grep -rn "ExpenseShareEntity" backend/src --include=*.ts | grep -v "modules/expenses/"`
Với mỗi danh sách entity tìm thấy (ví dụ `data-source.ts`, `app.module.ts`, `integration-module.ts`), thêm `ExpenseApprovalEntity` ngay sau `ExpenseShareEntity`. Nếu cấu hình dùng glob `**/*.entity.ts` thì bỏ qua file đó.

- [ ] **Bước 4: Hỗ trợ integration test** (`backend/src/test-support/integration-module.ts`)

1. Import `ExpenseApprovalEntity`, thêm vào `ENTITIES` sau `ExpenseShareEntity`.
2. Ngay trên `createIntegrationModule`, thêm:

```ts
/** DataSource của module test gần nhất — `seedExpense` dùng để duyệt hộ, giữ nguyên chữ ký cho 42 chỗ gọi. */
let seedDataSource: DataSource | undefined;

/** Mọi người đồng thuận (ghi thẳng SQL): test cũ cần khoản chi tính vào số dư ngay như trước ĐT-03. */
export async function approveAllForTest(ds: DataSource, expenseId: string): Promise<void> {
  await ds.query(
    `UPDATE expense_approvals SET decision = 'APPROVED', reason = NULL, decided_at = now() WHERE expense_id = $1`,
    [expenseId]
  );
  await ds.query(
    `UPDATE expenses SET status = 'ACTIVE' WHERE id = $1 AND status IN ('PENDING_APPROVAL', 'REJECTED')`,
    [expenseId]
  );
}
```

3. Trong `createIntegrationModule`, ngay trước `return moduleRef;`: `seedDataSource = moduleRef.get(DataSource);`
4. Thay `seedExpense`:

```ts
/** Tạo khoản chi chia đều qua ExpensesService thật, rồi duyệt hộ mọi người (mặc định) để khoản chi tính vào số dư. */
export async function seedExpense(
  expenses: ExpensesService,
  p: { groupId: string; payerUserId: string; payerMemberId: string; participantMemberIds: string[]; amount: string },
  opts: { approve?: boolean } = {}
): Promise<ExpenseResponseDto> {
  const dto = {
    title: 'Chi test',
    amount: p.amount,
    paidByMemberId: p.payerMemberId,
    spentAt: new Date().toISOString(),
    split: { kind: 'EQUAL', participants: p.participantMemberIds }
  } as CreateExpenseDto;
  const created = await expenses.createExpense(p.groupId, p.payerUserId, dto);
  if (opts.approve === false || created.status === 'ACTIVE') return created;
  if (!seedDataSource) throw new Error('seedExpense cần createIntegrationModule() chạy trước');
  await approveAllForTest(seedDataSource, created.id);
  return { ...created, status: 'ACTIVE' };
}
```

5. `purgeSeeded`: thêm dòng xoá đầu tiên (trước `DELETE FROM expense_shares`):

```ts
  await ds.query(
    `DELETE FROM expense_approvals WHERE expense_id IN (SELECT id FROM expenses WHERE group_id = ANY($1::uuid[]))`,
    [groupIds]
  );
```

- [ ] **Bước 5: Biên dịch** — chạy (trong `backend/`): `npx tsc --noEmit -p tsconfig.json`. Mong đợi: không lỗi. (Response DTO chưa có `status` mới: nếu `tsc` báo `ExpenseResponseDto.status` không nhận `PENDING_APPROVAL`, sửa luôn `dto/expense.dto.ts:312` thành `status: ExpenseStatus;` với `import { ExpenseStatus } from '../entities/expense.entity'` và cập nhật `@ApiProperty({ enum: ['ACTIVE','LOCKED','DELETED','PENDING_APPROVAL','REJECTED'] })`.)
- [ ] **Bước 6: Cập nhật `docs/superpowers/specs/schema.md`** — §4.10 dòng `status`: liệt kê 5 giá trị; thêm mục `expense_approvals` với đúng các cột/ràng buộc ở Bước 1.
- [ ] **Bước 7: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(db): bảng đồng thuận khoản chi`).

---

### Task 3: Tạo/sửa khoản chi sinh đồng thuận; API duyệt/từ chối

**Files:**
- Modify: `backend/src/modules/expenses/expenses.service.ts`
- Modify: `backend/src/modules/expenses/expenses.controller.ts`
- Modify: `backend/src/modules/expenses/dto/expense.dto.ts`
- Modify: `backend/src/modules/expenses/constants/expense-error-code.constant.ts`
- Modify: `backend/src/modules/ledger/enums/ledger-entry-type.enum.ts`
- Modify: `backend/src/modules/notifications/constants/notification-type.constant.ts` + `.spec.ts`
- Test: `backend/src/modules/expenses/expense-approval.integration.spec.ts` (mới)

**Interfaces:**
- Consumes: Task 1 (`requiredApprovers`, `initialDecisions`, `deriveStatus`), Task 2 (`ExpenseApprovalEntity`, `seedExpense`, `approveAllForTest`).
- Produces:
  - `ExpensesService.decideExpense(expenseId: string, actorUserId: string, decision: 'APPROVED' | 'REJECTED', reason: string | null): Promise<ExpenseResponseDto>`
  - `ExpenseResponseDto.approvals: ExpenseApprovalResponseDto[]` với `{ memberId: string; decision: ApprovalDecision; reason: string | null; decidedAt: Date | null }`
  - Route `POST expenses/:id/approve` (không body), `POST expenses/:id/reject` (body `{ reason }`), đều trả `ExpenseResponseDto`, HTTP 200.
  - Mã lỗi `EXPENSE_NOT_PENDING` (409), `NOT_APPROVER` (403).
  - Loại thông báo `EXPENSE_APPROVED`, `EXPENSE_REJECTED`; nhật ký `EXPENSE_APPROVED`, `EXPENSE_REJECTED`.

- [ ] **Bước 1: Viết integration test hỏng**

```ts
// backend/src/modules/expenses/expense-approval.integration.spec.ts
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { createIntegrationModule, eventually, purgeSeeded, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto } from './dto/expense.dto';
import { ExpensesService } from './expenses.service';

describe('Đồng thuận khoản chi — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let balances: BalancesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    balances = moduleRef.get(BalancesService);
  });

  afterAll(async () => {
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  });

  const group = async (n = 3) => {
    const g = await seedGroup(ds, n);
    seeded.groupIds.push(g.groupId);
    seeded.userIds.push(...g.userIds);
    return g;
  };

  const dto = (payer: string, participants: string[], amount = '90000'): CreateExpenseDto =>
    ({
      title: 'Ăn trưa',
      amount,
      paidByMemberId: payer,
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants }
    }) as CreateExpenseDto;

  const revisionOf = async (id: string) =>
    Number((await ds.query<{ revision: string }[]>(`SELECT revision FROM expenses WHERE id = $1`, [id]))[0].revision);

  it('tạo → chờ đồng thuận, số dư không đổi; đủ đồng thuận → ACTIVE, số dư đổi', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    expect(e.status).toBe('PENDING_APPROVAL');
    expect(e.approvals.find((a) => a.memberId === g.memberIds[0])?.decision).toBe('APPROVED');
    expect(Object.values(await balances.getBalances(g.groupId))).toEqual(['0', '0', '0']);

    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    const done = await expenses.decideExpense(e.id, g.userIds[2], 'APPROVED', null);

    expect(done.status).toBe('ACTIVE');
    expect((await balances.getBalances(g.groupId))[g.memberIds[0]]).toBe('60000');
  });

  it('chỉ người tạo vừa trả vừa chịu → ACTIVE ngay', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], [g.memberIds[0]]));
    expect(e.status).toBe('ACTIVE');
  });

  it('ghi hộ người khác trả: người trả cũng phải đồng thuận', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(
      g.groupId,
      g.userIds[0],
      dto(g.memberIds[1], [g.memberIds[0], g.memberIds[2]])
    );
    expect(e.approvals.map((a) => a.memberId).sort()).toEqual([...g.memberIds].sort());
  });

  it('từ chối → REJECTED kèm lý do; người từ chối đổi ý → về PENDING_APPROVAL', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    const rejected = await expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'Tôi không ăn');
    expect(rejected.status).toBe('REJECTED');
    expect(rejected.approvals.find((a) => a.memberId === g.memberIds[1])?.reason).toBe('Tôi không ăn');

    const back = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(back.status).toBe('PENDING_APPROVAL');
    expect(back.approvals.find((a) => a.memberId === g.memberIds[1])?.reason).toBeNull();
  });

  it('người không cần đồng thuận → 403 NOT_APPROVER; khoản đã ACTIVE → 409 EXPENSE_NOT_PENDING', async () => {
    const g = await group(3);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], [g.memberIds[0], g.memberIds[1]]));
    await expect(expenses.decideExpense(e.id, g.userIds[2], 'APPROVED', null)).rejects.toMatchObject({
      response: expect.objectContaining({ code: 'NOT_APPROVER' })
    });
    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    await expect(expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'muộn')).rejects.toMatchObject({
      response: expect.objectContaining({ code: 'EXPENSE_NOT_PENDING' })
    });
  });

  it('đồng thuận không tăng version nhưng tăng revision', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    const before = await revisionOf(e.id);
    const after = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(after.version).toBe(e.version);
    expect(await revisionOf(e.id)).toBeGreaterThan(before);
  });

  it('sửa tiền khoản đã ACTIVE → về PENDING_APPROVAL, ra khỏi số dư; sửa tên → giữ ACTIVE', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    const active = await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);

    const renamed = await expenses.updateExpense(e.id, g.userIds[0], { version: active.version, title: 'Ăn tối' });
    expect(renamed.status).toBe('ACTIVE');

    const repriced = await expenses.updateExpense(e.id, g.userIds[0], { version: renamed.version, amount: '50000' });
    expect(repriced.status).toBe('PENDING_APPROVAL');
    expect(repriced.approvals.find((a) => a.memberId === g.memberIds[1])?.decision).toBe('PENDING');
    expect(Object.values(await balances.getBalances(g.groupId))).toEqual(['0', '0']);
  });

  it('ĐT-11: chốt thanh toán (khoá khoản ACTIVE) bỏ qua khoản đang chờ đồng thuận', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    expect(await expenses.lockAllActiveExpenses(g.groupId)).toBe(0);
    expect((await expenses.getExpenseDetail(e.id, g.userIds[0])).status).toBe('PENDING_APPROVAL');
  });

  it('từ chối → người tạo nhận EXPENSE_REJECTED; đủ đồng thuận → người tạo nhận EXPENSE_APPROVED', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));
    await expenses.decideExpense(e.id, g.userIds[1], 'REJECTED', 'Sai số tiền');
    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);

    await eventually(async () => {
      const rows = await ds.query<{ type: string; body: string }[]>(
        `SELECT type, body FROM notifications WHERE user_id = $1 ORDER BY created_at`,
        [g.userIds[0]]
      );
      expect(rows.map((r) => r.type)).toEqual(['EXPENSE_REJECTED', 'EXPENSE_APPROVED']);
      expect(rows[0].body).toContain('Sai số tiền');
    });
  });
});
```

- [ ] **Bước 2: Xin phép chạy integration test trên Neon** (xem Ràng buộc chung). Được phép thì chạy:
`npx jest --config jest.integration.config.js --runInBand src/modules/expenses/expense-approval.integration.spec.ts`
Mong đợi: FAIL (`decideExpense` không tồn tại / `approvals` undefined). Nếu không được phép chạy: chạy `npx tsc --noEmit` và xác nhận lỗi biên dịch đúng ở `decideExpense`/`approvals`.

- [ ] **Bước 3: Mã lỗi, nhật ký, loại thông báo**

`expense-error-code.constant.ts`: thêm

```ts
  EXPENSE_NOT_PENDING: 'EXPENSE_NOT_PENDING',
  NOT_APPROVER: 'NOT_APPROVER',
  UNAPPROVED_EXPENSES_EXIST: 'UNAPPROVED_EXPENSES_EXIST'
```

`ledger-entry-type.enum.ts`: thêm sau `EXPENSE_OFFLINE_CHANGE_DISCARDED`:

```ts
  EXPENSE_APPROVED = 'EXPENSE_APPROVED',
  EXPENSE_REJECTED = 'EXPENSE_REJECTED',
```

`notification-type.constant.ts`: thêm sau `EXPENSE_UPDATED`:

```ts
  // Báo người tạo khi khoản chi đủ đồng thuận / bị từ chối (spec đồng thuận khoản chi).
  EXPENSE_APPROVED: { mandatory: false, ttlMs: HOUR },
  EXPENSE_REJECTED: { mandatory: false, ttlMs: HOUR },
```

`notification-type.constant.spec.ts`: đổi `'có đúng 13 loại…'` thành `'có đúng 15 loại…'` và `toHaveLength(13)` → `toHaveLength(15)`.

- [ ] **Bước 4: DTO** (`dto/expense.dto.ts`)

Thêm trước `export class ExpenseResponseDto`:

```ts
export class ExpenseApprovalResponseDto {
  @ApiProperty({ description: 'group_member_id của người cần đồng thuận' })
  memberId: string;

  @ApiProperty({ enum: ['PENDING', 'APPROVED', 'REJECTED'] })
  decision: 'PENDING' | 'APPROVED' | 'REJECTED';

  @ApiProperty({ nullable: true, description: 'Lý do không đồng thuận' })
  reason: string | null;

  @ApiProperty({ nullable: true })
  decidedAt: Date | null;
}

export class RejectExpenseDto {
  @ApiProperty({ description: 'Lý do không đồng thuận (1–500 ký tự)', example: 'Tôi không tham gia bữa này' })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(500)
  reason: string;
}
```

Trong `ExpenseResponseDto`, sau `shares`:

```ts
  @ApiProperty({
    type: [ExpenseApprovalResponseDto],
    description: 'Người cần đồng thuận; rỗng với khoản chi tạo trước khi có tính năng đồng thuận'
  })
  approvals: ExpenseApprovalResponseDto[];
```

Và `status` (dòng ~312) đổi thành `status: ExpenseStatus;` (import từ `../entities/expense.entity`), `@ApiProperty({ enum: ['ACTIVE', 'LOCKED', 'DELETED', 'PENDING_APPROVAL', 'REJECTED'] })`.

- [ ] **Bước 5: Service — kho, response, tạo**

Trong `expenses.service.ts`:

1. Import:

```ts
import { ApprovalDecision, deriveStatus, initialDecisions, requiredApprovers } from './approval-rules';
import { ExpenseApprovalEntity } from './entities/expense-approval.entity';
```

và thêm `In` vào import `typeorm`.

2. Constructor thêm: `@InjectRepository(ExpenseApprovalEntity) private readonly approvalRepo: Repository<ExpenseApprovalEntity>,` (sau `shareRepo`).

3. Thêm hàm riêng (đặt cạnh `saveShares`):

```ts
  /** ĐT-01/ĐT-02: ai cần đồng thuận, người tạo đồng thuận sẵn. Gọi TRƯỚC khi lưu để biết trạng thái ban đầu. */
  private async planApprovals(
    groupId: string,
    shares: Record<string, MoneyString>,
    payerMemberId: string,
    actorUserId: string
  ): Promise<Record<string, ApprovalDecision>> {
    const creator = await this.groupsService.getMembership(groupId, actorUserId);
    return initialDecisions(requiredApprovers(shares, payerMemberId), creator?.id ?? null);
  }

  /** Thay toàn bộ dòng đồng thuận của khoản chi (tạo mới, hoặc sửa tiền/chia/người trả — ĐT-07). */
  private async replaceApprovals(
    expenseId: string,
    decisions: Record<string, ApprovalDecision>
  ): Promise<ExpenseApprovalEntity[]> {
    await this.approvalRepo.delete({ expenseId });
    const now = new Date();
    return this.approvalRepo.save(
      Object.entries(decisions).map(([groupMemberId, decision]) =>
        this.approvalRepo.create({
          expenseId,
          groupMemberId,
          decision,
          reason: null,
          decidedAt: decision === 'APPROVED' ? now : null
        })
      )
    );
  }

  private approvalsOf(expenseIds: string[]): Promise<ExpenseApprovalEntity[]> {
    if (expenseIds.length === 0) return Promise.resolve([]);
    return this.approvalRepo.find({ where: { expenseId: In(expenseIds) }, order: { groupMemberId: 'ASC' } });
  }
```

4. `toResponse` nhận thêm tham số, sửa chữ ký và thân:

```ts
  private toResponse(
    e: ExpenseEntity,
    shares: ExpenseShareEntity[],
    approvals: ExpenseApprovalEntity[]
  ): ExpenseResponseDto {
    return {
      // ...giữ nguyên các field cũ...
      shares: shares.map((s) => ({ groupMemberId: s.groupMemberId, amount: s.amount })),
      approvals: approvals.map((a) => ({
        memberId: a.groupMemberId,
        decision: a.decision,
        reason: a.reason,
        decidedAt: a.decidedAt
      })),
      createdAt: e.createdAt,
      updatedAt: e.updatedAt
    };
  }
```

Cập nhật mọi chỗ gọi `toResponse` (tìm: `grep -n "toResponse(" expenses.service.ts`):
- `getExpenseDetail`: `return this.toResponse(expense, expense.shares ?? [], await this.approvalsOf([expense.id]));`
- `findIdempotentResult`: tương tự.
- `listExpenses`: trước `return`, `const approvals = await this.approvalsOf(items.map((e) => e.id));` rồi `items.map((e) => this.toResponse(e, e.shares ?? [], approvals.filter((a) => a.expenseId === e.id)))`.
- `createExpense`, `updateExpense`: xem bước 5.5 và 6.

5. `createExpense`: ngay sau `const shares = this.computeSharesOrThrow(...)`:

```ts
    const decisions = await this.planApprovals(groupId, shares, dto.paidByMemberId, actorUserId);
```

đổi `status: 'ACTIVE',` thành `status: deriveStatus(Object.values(decisions)),`; sau `const shareEntities = await this.saveShares(expense.id, shares);` thêm `const approvals = await this.replaceApprovals(expense.id, decisions);`; dòng cuối thành `return this.toResponse(expense, shareEntities, approvals);`.

- [ ] **Bước 6: Service — sửa**

Trong `updateExpense`:
- Trước `if (touchesBalance) {` khai báo `let approvals: ExpenseApprovalEntity[] | null = null;` và `let decisions: Record<string, ApprovalDecision> | null = null;`
- Trong khối `if (touchesBalance)`, sau `shareEntities = await this.saveShares(expense.id, shares);`:

```ts
      // ĐT-07: đổi tiền/chia/người trả → mọi người đồng thuận lại từ đầu, khoản chi ra khỏi số dư tới khi đủ.
      decisions = await this.planApprovals(expense.groupId, shares, payer, actorUserId);
      expense.status = deriveStatus(Object.values(decisions));
```

- Sau `const saved = await this.expenseRepo.save(expense);`:

```ts
    approvals = decisions ? await this.replaceApprovals(saved.id, decisions) : await this.approvalsOf([saved.id]);
```

- `this.notifyExpenseUpdated(actorUserId, saved, shareEntities);` → `this.notifyExpenseUpdated(actorUserId, saved, shareEntities, touchesBalance);`
- `return this.toResponse(saved, shareEntities, approvals);`

`deleteExpense` không cần đổi: đã cho xoá mọi trạng thái trừ `LOCKED`/`DELETED` (ĐT-08). Sửa mô tả Swagger của route DELETE trong controller: `'Xóa mềm khoản chi (không xoá được khoản đã khoá, chỉ người tạo)'`.

- [ ] **Bước 7: Service — duyệt/từ chối**

Thêm sau `deleteExpense`:

```ts
  /**
   * ĐT-04/ĐT-05/ĐT-06: một người cần đồng thuận trả lời. Khoá dòng khoản chi để hai người trả lời cùng lúc
   * không cùng đọc trạng thái cũ. Luôn UPDATE dòng `expenses` (kể cả khi trạng thái không đổi) để trigger tăng
   * `revision` — mobile thấy câu trả lời mới qua `/changes`. KHÔNG tăng `version`: bản sửa đang xếp hàng của
   * người tạo không bị VERSION_CONFLICT oan.
   */
  @Transactional()
  async decideExpense(
    expenseId: string,
    actorUserId: string,
    decision: 'APPROVED' | 'REJECTED',
    reason: string | null
  ): Promise<ExpenseResponseDto> {
    const expense = await this.lockExpenseForWrite(expenseId, actorUserId);
    if (expense.status !== 'PENDING_APPROVAL' && expense.status !== 'REJECTED') {
      throw new BusinessException(
        ExpenseErrorCode.EXPENSE_NOT_PENDING,
        'Khoản chi không còn chờ đồng thuận',
        HttpStatus.CONFLICT
      );
    }
    await this.groupsService.assertGroupWritable(expense.groupId);

    const member = await this.groupsService.getMembership(expense.groupId, actorUserId);
    const approvals = await this.approvalsOf([expense.id]);
    const mine = approvals.find((a) => a.groupMemberId === member?.id);
    if (!mine) {
      throw new BusinessException(
        ExpenseErrorCode.NOT_APPROVER,
        'Bạn không nằm trong danh sách cần đồng thuận khoản chi này',
        HttpStatus.FORBIDDEN
      );
    }

    mine.decision = decision;
    mine.reason = decision === 'REJECTED' ? reason : null;
    mine.decidedAt = new Date();
    await this.approvalRepo.save(mine);

    const before = expense.status;
    const status = deriveStatus(approvals.map((a) => a.decision));
    await this.expenseRepo
      .createQueryBuilder()
      .update(ExpenseEntity)
      .set({ status }) // TypeORM tự thêm updated_at; trigger BEFORE UPDATE tăng revision kể cả khi status không đổi
      .where('id = :id', { id: expense.id })
      .execute();
    const saved = await this.expenseRepo.findOneOrFail({ where: { id: expense.id }, relations: ['shares'] });

    this.ledgerService.appendAfterCommit({
      groupId: saved.groupId,
      actorUserId,
      action: decision === 'APPROVED' ? LedgerEntryType.EXPENSE_APPROVED : LedgerEntryType.EXPENSE_REJECTED,
      targetType: LedgerTargetType.EXPENSE,
      targetId: saved.id,
      beforeData: { status: before },
      afterData: { status, memberId: mine.groupMemberId, reason: mine.reason, title: saved.title, amount: saved.amount }
    });
    this.notifyDecision(actorUserId, saved, decision, mine.reason, before);

    return this.toResponse(saved, saved.shares ?? [], approvals);
  }
```

(`reason` đã được DTO kiểm; gọi từ code khác với `REJECTED` mà `reason` null sẽ bị CHECK của DB chặn.)

- [ ] **Bước 8: Service — thông báo**

Thêm hàm:

```ts
  /** Người tạo nhận EXPENSE_REJECTED (kèm lý do) khi bị từ chối, EXPENSE_APPROVED khi khoản chi vừa đủ đồng thuận. */
  private notifyDecision(
    actorUserId: string,
    expense: ExpenseEntity,
    decision: 'APPROVED' | 'REJECTED',
    reason: string | null,
    statusBefore: string
  ): void {
    if (expense.createdBy === actorUserId) return;
    const becameActive = expense.status === 'ACTIVE' && statusBefore !== 'ACTIVE';
    if (decision === 'APPROVED' && !becameActive) return;
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(expense.groupId);
      const actorName = members.find((m) => m.userId === actorUserId)?.user?.username ?? 'Một thành viên';
      const summary = `${expense.title} · ${formatVnd(expense.amount)}`;
      const type = decision === 'REJECTED' ? 'EXPENSE_REJECTED' : 'EXPENSE_APPROVED';
      return [
        {
          type,
          recipientIds: [expense.createdBy],
          title: decision === 'REJECTED' ? 'Khoản chi bị từ chối' : 'Khoản chi đã đủ đồng thuận',
          body: decision === 'REJECTED' ? `${actorName}: “${reason}” — ${summary}` : summary,
          data: { type, groupId: expense.groupId, expenseId: expense.id }
        }
      ];
    });
  }
```

Kiểm `getActiveMembers` có nạp quan hệ `user` không: `grep -n "getActiveMembers" -A8 backend/src/modules/groups/groups.service.ts`. Nếu không có `user`, thay dòng `actorName` bằng truy vấn:

```ts
      const [actor] = await this.expenseRepo.query<{ username: string }[]>(
        `SELECT username FROM users WHERE id = $1`,
        [actorUserId]
      );
      const actorName = actor?.username ?? 'Một thành viên';
```

(và bỏ biến `members`). Bản GroupsService rút gọn của integration test cũng phải chạy được với cách đã chọn.

Đổi tiêu đề trong `notifyExpenseCreated`:
- `title: 'Khoản chi mới'` → `title: expense.status === 'ACTIVE' ? 'Khoản chi mới' : 'Khoản chi mới cần bạn đồng thuận'`
- `title: 'Có người ghi bạn đã trả tiền'` → `title: expense.status === 'ACTIVE' ? 'Có người ghi bạn đã trả tiền' : 'Có người ghi bạn đã trả tiền — cần bạn xác nhận'`

`notifyExpenseUpdated` thêm tham số `touchesBalance: boolean`, tiêu đề:
`title: touchesBalance && expense.status !== 'ACTIVE' ? 'Khoản chi đã sửa — cần bạn đồng thuận lại' : 'Khoản chi đã được sửa'`.

- [ ] **Bước 9: Controller**

Import `RejectExpenseDto` từ `./dto/expense.dto`. Thêm trước `@Post('expenses/:id/offline-discards')`:

```ts
  @Post('expenses/:id/approve')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Đồng thuận khoản chi (người chịu phần chia hoặc người trả)',
    description:
      'Khoản chi phải đang PENDING_APPROVAL hoặc REJECTED (409 EXPENSE_NOT_PENDING nếu không). Người không cần đồng thuận → 403 NOT_APPROVER. Đủ đồng thuận → khoản chi chuyển ACTIVE và bắt đầu tính vào số dư.',
    responseType: ExpenseResponseDto,
    params: [EXPENSE_ID_PARAM]
  })
  approveExpense(@Param('id') expenseId: string, @CurrentUser() user: UserEntity) {
    return this.expensesService.decideExpense(expenseId, user.id, 'APPROVED', null);
  }

  @Post('expenses/:id/reject')
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Không đồng thuận khoản chi, kèm lý do',
    description:
      'Khoản chi chuyển REJECTED và được trả về người tạo để sửa hoặc xoá. Người từ chối có thể đồng thuận lại sau.',
    bodyType: RejectExpenseDto,
    responseType: ExpenseResponseDto,
    params: [EXPENSE_ID_PARAM]
  })
  rejectExpense(@Param('id') expenseId: string, @CurrentUser() user: UserEntity, @Body() dto: RejectExpenseDto) {
    return this.expensesService.decideExpense(expenseId, user.id, 'REJECTED', dto.reason);
  }
```

- [ ] **Bước 10: Unit test cũ** — chạy `npx jest src/modules/expenses src/modules/notifications`. `expenses.service.spec.ts` dựng service bằng `new ExpensesService(...)` hoặc module giả: thêm repo giả `approvalRepo` (`{ delete: jest.fn(), save: jest.fn(async (x) => x), create: jest.fn((x) => x), find: jest.fn(async () => []) }`) vào đúng vị trí tham số thứ 3 và `getMembership` vào GroupsService giả nếu thiếu. Sửa các assertion `status: 'ACTIVE'` khi test tạo khoản chi nhiều người → `'PENDING_APPROVAL'`. Mong đợi: PASS.
- [ ] **Bước 11: Integration** (đã được phép ở Bước 2) — chạy lại file spec ở Bước 2. Mong đợi: PASS 9 test.
- [ ] **Bước 12: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(expenses): đồng thuận khoản chi — tạo, sửa, duyệt, từ chối`).

---

### Task 4: Các chỗ đọc — thống kê, tổng chi, tìm kiếm, Chi riêng, đồng bộ

**Files:**
- Modify: `backend/src/modules/statistics/statistics.service.ts:177,221,234`
- Modify: `backend/src/modules/expenses/expenses.service.ts` (`getTotalSpent`)
- Modify: `backend/src/modules/expenses/search/dto/search-expenses-query.dto.ts:43-47`
- Modify: `backend/src/modules/hidden-groups/hidden-groups.service.ts:~100-150` + DTO `DebtBookExpenseDto`
- Modify: `backend/src/modules/sync/sync.service.ts`, `backend/src/modules/sync/dto/changes-response.dto.ts`
- Test: thêm 2 test vào `expense-approval.integration.spec.ts`

**Interfaces — Produces:** `ExpenseChangeDto.approvals` cùng shape `ExpenseApprovalResponseDto` nhưng `decidedAt: string | null` (ISO); `DebtBookExpenseDto.status: string`.

- [ ] **Bước 1: Test hỏng** — thêm vào `expense-approval.integration.spec.ts` (import `SyncService` từ `src/modules/sync/sync.service`; nếu module test chưa có `SyncService`, dựng thẳng `new SyncService(ds)`):

```ts
  it('/changes gửi kèm approvals; tổng chi chỉ tính khoản đã đồng thuận', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    const changes = await new SyncService(ds).getChanges(g.groupId, 0, 100);
    const row = changes.expenses.find((x) => x.id === e.id)!;
    expect(row.status).toBe('PENDING_APPROVAL');
    expect(row.approvals.map((a) => a.decision).sort()).toEqual(['APPROVED', 'PENDING']);
    expect(await expenses.getTotalSpent(g.groupId)).toBe('0');

    await expenses.decideExpense(e.id, g.userIds[1], 'APPROVED', null);
    expect(await expenses.getTotalSpent(g.groupId)).toBe('90000');
  });
```

Chạy (đã được phép): file spec như Task 3. Mong đợi: FAIL ở `row.approvals` undefined.

- [ ] **Bước 2: Đồng bộ** — `sync.service.ts`:
  - `ExpenseRow` thêm `approvals: { memberId: string; decision: 'PENDING' | 'APPROVED' | 'REJECTED'; reason: string | null; decidedAt: string | null }[];`
  - Trong `EXPENSES_SQL`, sau khối `AS shares`, thêm (truy vấn con riêng để không nhân dòng với `shares`):

```sql
         , COALESCE((
           SELECT json_agg(json_build_object('memberId', a.group_member_id, 'decision', a.decision,
                                             'reason', a.reason, 'decidedAt', a.decided_at)
                           ORDER BY a.group_member_id)
             FROM expense_approvals a WHERE a.expense_id = e.id
         ), '[]') AS approvals
```

  - Map thêm `approvals: r.approvals,`.
  - `changes-response.dto.ts`: thêm class `ApprovalChangeDto` (`memberId`, `decision` enum, `reason` nullable, `decidedAt` nullable ISO8601) và trường `approvals: ApprovalChangeDto[]` trong `ExpenseChangeDto`; `status` enum + kiểu thêm `'PENDING_APPROVAL' | 'REJECTED'`.

- [ ] **Bước 3: Tổng chi** — `getTotalSpent`: `where: { groupId, status: In(['ACTIVE', 'LOCKED']) }`; comment đầu hàm giữ "(ACTIVE + LOCKED)". `listExpenses` GIỮ `!= DELETED` (danh sách hiện cả khoản chờ).

- [ ] **Bước 4: Thống kê** — `statistics.service.ts`: hai chỗ `status: Not('DELETED')` → `status: In(['ACTIVE', 'LOCKED'])`; `matchesPeriod` dòng đầu → `if (expense.status !== 'ACTIVE' && expense.status !== 'LOCKED') return false;`. Bỏ `Not` khỏi import nếu không còn dùng.

- [ ] **Bước 5: Tìm kiếm** — `search-expenses-query.dto.ts`:

```ts
  @ApiPropertyOptional({ description: 'ACTIVE,LOCKED,PENDING_APPROVAL,REJECTED — bỏ trống nghĩa là mọi trạng thái trừ đã xoá' })
  @IsOptional()
  @Transform(toCsvArray)
  @IsArray()
  @IsIn(['ACTIVE', 'LOCKED', 'PENDING_APPROVAL', 'REJECTED'], { each: true })
  statuses?: ('ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED')[];
```

  Kiểm `expense-search.service.ts` không ép kiểu `statuses` sang `'ACTIVE' | 'LOCKED'` ở chỗ khác (`grep -n "statuses" -r backend/src/modules/expenses/search`).

- [ ] **Bước 6: Chi riêng** — `hidden-groups.service.ts` `listExpenses`:
  - `JOIN expenses e ON e.group_id = my.group_id AND e.status IN ('ACTIVE', 'LOCKED')` → `... AND e.status <> 'DELETED'`
  - SELECT thêm `e.status,`; kiểu `ExpenseRow` (trong file) thêm `status: string;`; phần map thêm `status: r.status,`.
  - `DebtBookExpenseDto` thêm:

```ts
  @ApiProperty({ enum: ['ACTIVE', 'LOCKED', 'PENDING_APPROVAL', 'REJECTED'] })
  status: string;
```

  `listDebts` không đổi (đi qua `getBalances`).

- [ ] **Bước 7: Chạy** — `npx tsc --noEmit`, `npx jest src/modules/statistics src/modules/hidden-groups src/modules/sync src/modules/expenses`, rồi integration file đồng thuận. Mong đợi: tất cả PASS.
- [ ] **Bước 8: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat: chỉ tính khoản chi đã đồng thuận vào thống kê, tổng chi; đồng bộ kèm approvals`).

---

### Task 5: Chặn rời nhóm / xoá thành viên / lưu trữ khi còn khoản chưa duyệt (ĐT-09)

**Files:**
- Modify: `backend/src/modules/balances/balances.service.ts` (`BALANCE_ERRORS`, `assertAllZero`, `assertMemberZero`, hàm mới)
- Test: thêm vào `expense-approval.integration.spec.ts`

- [ ] **Bước 1: Test hỏng**

```ts
  it('ĐT-09: còn khoản chưa đồng thuận → không rời nhóm, không lưu trữ', async () => {
    const g = await group(2);
    const e = await expenses.createExpense(g.groupId, g.userIds[0], dto(g.memberIds[0], g.memberIds));

    await expect(balances.assertMemberZero(g.groupId, g.memberIds[1])).rejects.toMatchObject({
      response: expect.objectContaining({ code: 'UNAPPROVED_EXPENSES_EXIST' })
    });
    await expect(balances.assertAllZero(g.groupId)).rejects.toMatchObject({
      response: expect.objectContaining({ code: 'UNAPPROVED_EXPENSES_EXIST' })
    });

    await expenses.deleteExpense(e.id, g.userIds[0]);
    await expect(balances.assertMemberZero(g.groupId, g.memberIds[1])).resolves.toBeUndefined();
  });
```

Chạy file spec → FAIL (resolve thay vì reject).

Kiểm trước mã lỗi lộ ra ở `response.code`: `grep -n "class BusinessException" -A15 backend/src/common/exceptions/business.exception.ts`. Nếu mã lỗi nằm ở chỗ khác (ví dụ `getResponse().errorCode`), sửa `toMatchObject` ở cả Task 3 và Task 5 cho khớp.

- [ ] **Bước 2: Cài đặt** — trong `BALANCE_ERRORS` thêm `UNAPPROVED_EXPENSES_EXIST: 'UNAPPROVED_EXPENSES_EXIST'`. Thêm hàm:

```ts
  /**
   * ĐT-09: khoản chi chưa đồng thuận không nằm trong số dư, nên "số dư bằng 0" chưa đủ để rời nhóm. Thành viên
   * dính khoản chưa duyệt (người tạo hoặc người cần đồng thuận) phải xử lý xong trước; `memberId` bỏ trống = cả nhóm.
   */
  private async assertNoUnapproved(groupId: string, memberId?: string): Promise<void> {
    const [{ n }] = await this.memberRepo.query<{ n: string }[]>(
      `SELECT count(*)::text AS n
         FROM expenses e
        WHERE e.group_id = $1 AND e.status IN ('PENDING_APPROVAL', 'REJECTED')
          AND ($2::uuid IS NULL
               OR e.created_by = (SELECT user_id FROM group_members WHERE id = $2::uuid)
               OR EXISTS (SELECT 1 FROM expense_approvals a WHERE a.expense_id = e.id AND a.group_member_id = $2::uuid))`,
      [groupId, memberId ?? null]
    );
    if (n !== '0') {
      throw new BusinessException(
        BALANCE_ERRORS.UNAPPROVED_EXPENSES_EXIST,
        `Còn ${n} khoản chi chưa được đồng thuận. Hãy đồng thuận, sửa hoặc xoá chúng trước.`,
        HttpStatus.BAD_REQUEST
      );
    }
  }
```

Gọi `await this.assertNoUnapproved(groupId);` ở dòng đầu `assertAllZero` và `await this.assertNoUnapproved(groupId, memberId);` ở dòng đầu `assertMemberZero`.

- [ ] **Bước 3: Chạy** — `npx jest src/modules/balances src/modules/groups` (unit, dùng mock nên không bị ảnh hưởng) rồi integration file đồng thuận. Mong đợi: PASS.
- [ ] **Bước 4: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(groups): chặn rời/lưu trữ nhóm khi còn khoản chi chưa đồng thuận`).

---

### Task 6: Chạy lại toàn bộ test backend, sửa test cũ

- [ ] **Bước 1:** `npm test` (unit). Sửa mọi test cũ hỏng do `status` mới hoặc tham số `toResponse`/repo mới — chỉ sửa test, không đổi hành vi.
- [ ] **Bước 2 (đã được phép chạy Neon):** `npm run test:integration`. Test hỏng do khoản chi tạo trực tiếp bằng `expenses.createExpense(...)` rồi kiểm số dư/thanh toán: thêm `await approveAllForTest(ds, created.id)` ngay sau lệnh tạo (import từ `src/test-support/integration-module`). Liệt kê chỗ cần xem: `grep -rn "createExpense(\|createExpenseOnce(" backend/src --include=*.integration.spec.ts`. Test của luồng định kỳ (`recurring`) tạo khoản chi qua quy tắc: khoản chi sinh ra sẽ `PENDING_APPROVAL` nếu có người khác chịu — nếu test kiểm số dư/nhắc nợ thì duyệt hộ bằng SQL: `UPDATE expense_approvals SET decision='APPROVED', decided_at=now() WHERE expense_id IN (SELECT id FROM expenses WHERE group_id=$1); UPDATE expenses SET status='ACTIVE' WHERE group_id=$1 AND status='PENDING_APPROVAL'` (viết thành helper `approveGroupForTest(ds, groupId)` trong `integration-module.ts` nếu cần ở ≥2 file).
- [ ] **Bước 3:** `npx tsc --noEmit` và `npm run lint` (chỉ xem; `lint` có `--fix`, kiểm `git diff` sau đó).
- [ ] **Bước 4:** Hỏi người dùng có revert migration trên Neon không (backend Render chưa deploy code mới mà DB đã có CHECK mới — vô hại vì giá trị cũ vẫn hợp lệ; revert khi người dùng muốn DB giữ nguyên tới lúc deploy).
- [ ] **Bước 5: Dừng, tóm tắt, hỏi commit** (gợi ý: `test: cập nhật test tích hợp theo đồng thuận khoản chi`).

---

### Task 7: Mobile — mô hình, quy tắc trên máy, hàng đợi ngoại tuyến

**Files:**
- Modify: `mobile/lib/features/expenses/data/expenses_service.dart`
- Create: `mobile/lib/features/expenses/domain/expense_approval.dart`
- Modify: `mobile/lib/core/offline/queue/outbox_store.dart` (`_normalize`)
- Modify: `mobile/lib/features/expenses/domain/expense_diff.dart` (`previewForUpdate`)
- Modify: `mobile/lib/features/expenses/presentation/create_expense_screen.dart` (`_saveToOutbox`, `_saveChange`)
- Modify: `mobile/lib/core/offline/sync/outbox_sender.dart` (`expenseChangeFromResponse`)
- Modify: `mobile/lib/core/offline/cache/expense_filter.dart` (`sumAmounts`)
- Test: `mobile/test/features/expenses/expense_approval_test.dart` (mới), `mobile/test/features/expenses/expense_diff_test.dart`

**Interfaces — Produces:**
- `class ExpenseApproval { String memberId; String decision; String? reason; }` + `ExpenseApproval.fromJson`
- `ExpenseSummary.approvals: List<ExpenseApproval>` (mặc định rỗng)
- `String approvalStatusFor({required String paidByMemberId, required Map<String, String> shares, required String? creatorMemberId})`
- `bool canDecide(ExpenseSummary e, String? myMemberId)` — tôi có dòng đồng thuận và khoản chưa `ACTIVE`.
- `bool awaitsMyDecision(ExpenseSummary e, String? myMemberId)` — dòng của tôi đang `PENDING`.
- `Map<String, dynamic> previewForUpdate(Map<String, dynamic> base, ExpenseFormValues form, {String? creatorMemberId})`
- `ExpensesService.approveExpense(String expenseId)`, `ExpensesService.rejectExpense(String expenseId, String reason)` — `Future<void>`.

- [ ] **Bước 1: Test hỏng**

```dart
// mobile/test/features/expenses/expense_approval_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/domain/expense_approval.dart';

ExpenseSummary _expense(String status, List<Map<String, dynamic>> approvals) => ExpenseSummary.fromJson({
      'id': 'e1',
      'title': 'Ăn trưa',
      'amount': '90000',
      'paidByMemberId': 'a',
      'createdByUserId': 'u-a',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': status,
      'shares': [
        {'groupMemberId': 'a', 'amount': '45000'},
        {'groupMemberId': 'b', 'amount': '45000'},
      ],
      'approvals': approvals,
    });

void main() {
  test('ĐT-01/02: chỉ người tạo cần đồng thuận → ACTIVE, có người khác → PENDING_APPROVAL', () {
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '100'}, creatorMemberId: 'a'), 'ACTIVE');
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '50', 'b': '50'}, creatorMemberId: 'a'),
        'PENDING_APPROVAL');
    expect(approvalStatusFor(paidByMemberId: 'b', shares: {'a': '100'}, creatorMemberId: 'a'), 'PENDING_APPROVAL');
  });

  test('ĐT-01: phần chia 0đ không cần đồng thuận', () {
    expect(approvalStatusFor(paidByMemberId: 'a', shares: {'a': '100', 'b': '0'}, creatorMemberId: 'a'), 'ACTIVE');
  });

  test('đọc approvals từ JSON; thiếu trường → rỗng', () {
    final e = _expense('PENDING_APPROVAL', [
      {'memberId': 'b', 'decision': 'REJECTED', 'reason': 'Sai tiền', 'decidedAt': null},
    ]);
    expect(e.approvals.single.reason, 'Sai tiền');
    final json = {
      'id': 'e2', 'title': 't', 'amount': '1', 'paidByMemberId': 'a', 'createdByUserId': 'u',
      'spentAt': '2026-12-11T00:00:00.000Z', 'status': 'ACTIVE', 'shares': <dynamic>[],
    };
    expect(ExpenseSummary.fromJson(json).approvals, isEmpty);
  });

  test('canDecide / awaitsMyDecision', () {
    final pending = _expense('PENDING_APPROVAL', [
      {'memberId': 'a', 'decision': 'APPROVED'},
      {'memberId': 'b', 'decision': 'PENDING'},
    ]);
    expect(canDecide(pending, 'b'), isTrue);
    expect(awaitsMyDecision(pending, 'b'), isTrue);
    expect(awaitsMyDecision(pending, 'a'), isFalse);
    expect(canDecide(pending, 'c'), isFalse);

    final active = _expense('ACTIVE', [
      {'memberId': 'b', 'decision': 'APPROVED'},
    ]);
    expect(canDecide(active, 'b'), isFalse);
  });
}
```

Thêm vào `mobile/test/features/expenses/expense_diff_test.dart` (theo cách dựng `base`/`form` sẵn có trong file — dùng lại helper của file nếu có):

```dart
  test('previewForUpdate: đổi tiền → PENDING_APPROVAL và xoá approvals cũ; đổi tên → giữ trạng thái', () {
    final base = <String, dynamic>{
      'title': 'Ăn', 'description': null, 'amount': '100', 'paidByMemberId': 'a',
      'spentAt': '2026-12-11T00:00:00.000Z', 'receiptUrl': null, 'categoryId': null, 'splitType': 'EQUAL',
      'status': 'ACTIVE',
      'shares': [{'groupMemberId': 'a', 'amount': '50'}, {'groupMemberId': 'b', 'amount': '50'}],
      'approvals': [{'memberId': 'b', 'decision': 'APPROVED'}],
    };
    ExpenseFormValues form({String title = 'Ăn', String amount = '100', Map<String, String>? shares}) => (
          title: title, description: '', amount: amount, paidByMemberId: 'a',
          spentAt: '2026-12-11T00:00:00.000Z', receiptUrl: null, categoryId: null, splitType: 'EQUAL',
          split: {'kind': 'EQUAL', 'participants': ['a', 'b']},
          shares: shares ?? {'a': '50', 'b': '50'},
        );

    final renamed = previewForUpdate(base, form(title: 'Ăn tối'), creatorMemberId: 'a');
    expect(renamed['status'], 'ACTIVE');
    expect(renamed['approvals'], isNotEmpty);

    final repriced = previewForUpdate(base, form(amount: '200', shares: {'a': '100', 'b': '100'}), creatorMemberId: 'a');
    expect(repriced['status'], 'PENDING_APPROVAL');
    expect(repriced['approvals'], isEmpty);
  });
```

Chạy (trong `mobile/`): `flutter test -j 1 test/features/expenses/expense_approval_test.dart test/features/expenses/expense_diff_test.dart`
Mong đợi: FAIL (thiếu `expense_approval.dart`, `approvals`, tham số `creatorMemberId`).

- [ ] **Bước 2: Mô hình** — `expenses_service.dart`, thêm sau `ExpenseShareSummary`:

```dart
/// Một người cần đồng thuận khoản chi (spec đồng thuận khoản chi, ĐT-01).
class ExpenseApproval {
  const ExpenseApproval({required this.memberId, required this.decision, this.reason});

  final String memberId;

  /// 'PENDING' | 'APPROVED' | 'REJECTED'.
  final String decision;

  /// Lý do không đồng thuận.
  final String? reason;

  factory ExpenseApproval.fromJson(Map<String, dynamic> json) => ExpenseApproval(
        memberId: json['memberId'] as String,
        decision: json['decision'] as String,
        reason: json['reason'] as String?,
      );
}
```

`ExpenseSummary`: thêm tham số `this.approvals = const []` vào constructor, trường `final List<ExpenseApproval> approvals;`, đổi comment `status` thành `/// 'ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED' — danh sách không bao giờ trả về 'DELETED'.`, và trong `fromJson`:

```dart
      approvals: (json['approvals'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExpenseApproval.fromJson)
          .toList(),
```

`ExpensesService` thêm:

```dart
  /// Đồng thuận khoản chi — chỉ khi có mạng (ĐT-13), không vào hàng đợi.
  Future<void> approveExpense(String expenseId) => _dio.post<void>('/expenses/$expenseId/approve');

  /// Không đồng thuận, [reason] bắt buộc (1–500 ký tự).
  Future<void> rejectExpense(String expenseId, String reason) =>
      _dio.post<void>('/expenses/$expenseId/reject', data: {'reason': reason});
```

- [ ] **Bước 3: Quy tắc trên máy**

```dart
// mobile/lib/features/expenses/domain/expense_approval.dart
import '../data/expenses_service.dart';

/// Trạng thái còn chờ mọi người trả lời — chưa tính vào số dư (ĐT-03).
const awaitingApprovalStatuses = {'PENDING_APPROVAL', 'REJECTED'};

/// ĐT-01/ĐT-02, khớp `requiredApprovers` + `initialDecisions` + `deriveStatus` ở backend: trạng thái máy tự gán cho
/// khoản tạo/sửa tiền khi chưa có phản hồi máy chủ. Lệch backend thì số dư trên máy lệch tới lượt đồng bộ sau.
String approvalStatusFor({
  required String paidByMemberId,
  required Map<String, String> shares,
  required String? creatorMemberId,
}) {
  final approvers = {
    paidByMemberId,
    for (final e in shares.entries)
      if (BigInt.parse(e.value) > BigInt.zero) e.key,
  };
  return approvers.every((id) => id == creatorMemberId) ? 'ACTIVE' : 'PENDING_APPROVAL';
}

/// Tôi được bấm Đồng thuận / Không đồng thuận (ĐT-04): có dòng của tôi và khoản chưa đủ đồng thuận.
bool canDecide(ExpenseSummary e, String? myMemberId) =>
    myMemberId != null &&
    awaitingApprovalStatuses.contains(e.status) &&
    e.approvals.any((a) => a.memberId == myMemberId);

/// Khoản đang chờ đúng tôi trả lời — đếm cho banner, nhãn "Chờ bạn đồng thuận".
bool awaitsMyDecision(ExpenseSummary e, String? myMemberId) =>
    canDecide(e, myMemberId) && e.approvals.any((a) => a.memberId == myMemberId && a.decision == 'PENDING');
```

- [ ] **Bước 4: Hàng đợi ngoại tuyến**

`outbox_store.dart` `_normalize`:

```dart
  Map<String, dynamic> _normalize(Map<String, dynamic> preview, String localId, String ownerUserId) =>
      {...preview, 'id': localId, 'createdByUserId': ownerUserId, 'status': preview['status'] ?? 'ACTIVE'};
```

`expense_diff.dart`: thêm `import 'expense_approval.dart';`, thay `previewForUpdate`:

```dart
/// Bản hiển thị của khoản chi sau khi sửa: gốc + giá trị form. Đổi tiền/chia/người trả → chờ đồng thuận lại
/// (ĐT-07); danh sách đồng thuận cũ bỏ đi, lượt đồng bộ sau lấy bản máy chủ.
Map<String, dynamic> previewForUpdate(Map<String, dynamic> base, ExpenseFormValues form, {String? creatorMemberId}) {
  final moneyChanged = diffExpenseUpdate(base, form).containsKey('amount');
  return {
    ...base,
    'title': form.title,
    'description': form.description.isEmpty ? null : form.description,
    'amount': form.amount,
    'paidByMemberId': form.paidByMemberId,
    'spentAt': form.spentAt,
    'receiptUrl': form.receiptUrl ?? base['receiptUrl'],
    'categoryId': form.categoryId,
    'splitType': form.splitType,
    'shares': [
      for (final e in form.shares.entries) {'groupMemberId': e.key, 'amount': e.value},
    ],
    if (moneyChanged)
      'status': approvalStatusFor(
          paidByMemberId: form.paidByMemberId, shares: form.shares, creatorMemberId: creatorMemberId),
    if (moneyChanged) 'approvals': const <Map<String, dynamic>>[],
  };
}
```

`create_expense_screen.dart`:
- Thêm `import '../domain/expense_approval.dart';`.
- Trong `_saveToOutbox`, sau khi có `myUserId`: `final myMemberId = group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNull;` và thêm vào map `preview`:

```dart
      'status': approvalStatusFor(
          paidByMemberId: _selectedPayerMemberId!, shares: shares, creatorMemberId: myMemberId),
```

- Trong `_saveChange`: `final preview = previewForUpdate(base, form, creatorMemberId: group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNull);`

`outbox_sender.dart` `expenseChangeFromResponse`: thêm `'approvals': d['approvals'],` sau `'shares'`.

`expense_filter.dart` `sumAmounts`:

```dart
/// Tổng tiền các khoản tính vào số liệu: bỏ khoản lỗi/chờ xoá và khoản chưa đủ đồng thuận (khớp `getTotalSpent`).
String sumAmounts(Iterable<CachedExpense> items) => formatMoney(
      items
          .where((e) => e.counts && const {'ACTIVE', 'LOCKED'}.contains(e.summary.status))
          .fold(BigInt.zero, (total, e) => total + parseMoney(e.summary.amount)),
    );
```

- [ ] **Bước 5: Chạy** — `flutter test -j 1 test/features/expenses test/core/offline`. Mong đợi: PASS (test cũ của `outbox_store` vẫn thấy `'status': 'ACTIVE'` vì preview của chúng không có `status`). Rồi `flutter analyze lib test` — không lỗi mới.
- [ ] **Bước 6: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(mobile): mô hình đồng thuận và trạng thái khoản chi ngoại tuyến`).

---

### Task 8: Mobile — bảng chi tiết: danh sách đồng thuận, nút, hộp thoại lý do

**Files:**
- Modify: `mobile/lib/features/expenses/presentation/expense_detail_sheet.dart`
- Test: `mobile/test/features/expenses/expense_detail_sheet_test.dart` (mới)

**Interfaces — Consumes:** Task 7 (`canDecide`, `ExpenseApproval`, `approveExpense`, `rejectExpense`); `groupSyncEngineProvider.refresh(groupId, force: true)`; `connectivityStateProvider`.

- [ ] **Bước 1: Test hỏng**

```dart
// mobile/test/features/expenses/expense_detail_sheet_test.dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/presentation/expense_detail_sheet.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _FakeExpenses extends ExpensesService {
  _FakeExpenses() : super(dio: Dio());
  final calls = <String>[];

  @override
  Future<void> approveExpense(String expenseId) async => calls.add('approve:$expenseId');

  @override
  Future<void> rejectExpense(String expenseId, String reason) async => calls.add('reject:$expenseId:$reason');
}

class _RecordingEngine extends GroupSyncEngine {
  _RecordingEngine() : super(store: InMemoryLocalStore(), syncApi: FakeSyncApi(), groups: FakeGroupsService());
  final refreshed = <String>[];

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async => refreshed.add(groupId);
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

final _group = GroupDetail(
  id: 'g1',
  name: 'Nhóm',
  avatarUrl: null,
  status: 'ACTIVE',
  myRole: 'MEMBER',
  joinApproval: 'AUTO',
  members: [
    GroupMember(id: 'a', userId: 'u-a', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime(2026)),
    GroupMember(id: 'b', userId: 'u-b', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime(2026)),
  ],
);

CachedExpense _pending() => CachedExpense.fromJson({
      'id': 'e1',
      'title': 'Ăn trưa',
      'amount': '90000',
      'paidByMemberId': 'a',
      'createdByUserId': 'u-a',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': 'PENDING_APPROVAL',
      'shares': [
        {'groupMemberId': 'a', 'amount': '45000'},
        {'groupMemberId': 'b', 'amount': '45000'},
      ],
      'approvals': [
        {'memberId': 'a', 'decision': 'APPROVED'},
        {'memberId': 'b', 'decision': 'PENDING'},
      ],
    });

Future<(_FakeExpenses, _RecordingEngine)> _pump(WidgetTester tester, {required String myMemberId}) async {
  final service = _FakeExpenses();
  final engine = _RecordingEngine();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      expensesServiceProvider.overrideWithValue(service),
      groupSyncEngineProvider.overrideWithValue(engine),
      networkStatusProvider.overrideWith(_Online.new),
      deviceOnlineProvider.overrideWith(_DeviceOnline.new),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showExpenseDetailSheet(context, group: _group, expense: _pending(), myMemberId: myMemberId),
            child: const Text('mở'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('mở'));
  await tester.pumpAndSettle();
  return (service, engine);
}

void main() {
  testWidgets('người cần đồng thuận bấm Đồng thuận → gọi API, đồng bộ lại nhóm', (tester) async {
    final (service, engine) = await _pump(tester, myMemberId: 'b');
    expect(find.text('Chờ đồng thuận'), findsOneWidget);

    await tester.tap(find.text('Đồng thuận'));
    await tester.pumpAndSettle();

    expect(service.calls, ['approve:e1']);
    expect(engine.refreshed, ['g1']);
  });

  testWidgets('Không đồng thuận: lý do trống không gửi được; nhập lý do → gửi kèm lý do', (tester) async {
    final (service, _) = await _pump(tester, myMemberId: 'b');

    await tester.tap(find.text('Không đồng thuận'));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Gửi');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('reject-reason-field')), '  Tôi không ăn ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(service.calls, ['reject:e1:Tôi không ăn']);
  });

  testWidgets('người tạo đã đồng thuận sẵn vẫn thấy trạng thái từng người', (tester) async {
    await _pump(tester, myMemberId: 'a');
    expect(find.text('Đã đồng thuận'), findsOneWidget);
    expect(find.text('Chưa trả lời'), findsOneWidget);
  });
}
```

Ghi chú khi chạy: nếu `GroupMember`/`GroupDetail` có thêm tham số bắt buộc, hoặc `NetworkStatusNotifier`/`DeviceOnlineNotifier` khác tên, sửa test theo đúng mã nguồn (xem `test/features/expenses/expense_categories_sheet_test.dart`). Nếu `InMemoryLocalStore` cần tham số, dùng giống `test/core/offline/group_finance_test.dart`.

Chạy: `flutter test -j 1 test/features/expenses/expense_detail_sheet_test.dart` → FAIL (không có nút).

- [ ] **Bước 2: Cài đặt** — trong `expense_detail_sheet.dart`:

Imports thêm:

```dart
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/network/app_failure.dart'; // dùng chung `userMessage` — kiểm đúng đường dẫn bằng: grep -rn "String userMessage(" lib
import '../data/expenses_service.dart';
import '../domain/expense_approval.dart';
```

Trong `build`, chèn sau vòng `for (final share in item.shares)` (trước khối `receiptUrl`):

```dart
          if (item.approvals.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(_approvalHeading(item.status), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final a in item.approvals)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(_name(a.memberId))),
                        _DecisionLabel(decision: a.decision),
                      ],
                    ),
                    if (a.decision == 'REJECTED' && a.reason != null)
                      Text('“${a.reason}”', style: muted),
                  ],
                ),
              ),
          ],
          if (canDecide(item, myMemberId) && expense.syncState == SyncState.synced) ...[
            const SizedBox(height: 16),
            _ApprovalActions(groupId: group.id, expenseId: item.id),
          ],
```

Thêm vào class `ExpenseDetailSheet`:

```dart
  static String _approvalHeading(String status) => switch (status) {
        'PENDING_APPROVAL' => 'Chờ đồng thuận',
        'REJECTED' => 'Bị từ chối — người tạo cần sửa hoặc xoá',
        _ => 'Đồng thuận',
      };
```

Thêm cuối file:

```dart
class _DecisionLabel extends StatelessWidget {
  const _DecisionLabel({required this.decision});

  final String decision;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (decision) {
      'APPROVED' => ('Đã đồng thuận', scheme.primary),
      'REJECTED' => ('Không đồng thuận', scheme.error),
      _ => ('Chưa trả lời', scheme.onSurfaceVariant),
    };
    return Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color));
  }
}

/// Nút Đồng thuận / Không đồng thuận — chỉ khi có mạng (ĐT-13). Xong thì kéo lại nhóm và đóng bảng.
class _ApprovalActions extends ConsumerStatefulWidget {
  const _ApprovalActions({required this.groupId, required this.expenseId});

  final String groupId;
  final String expenseId;

  @override
  ConsumerState<_ApprovalActions> createState() => _ApprovalActionsState();
}

class _ApprovalActionsState extends ConsumerState<_ApprovalActions> {
  bool _busy = false;

  Future<void> _decide({required bool approve}) async {
    String? reason;
    if (!approve) {
      reason = await showRejectReasonDialog(context);
      if (reason == null) return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final service = ref.read(expensesServiceProvider);
      if (approve) {
        await service.approveExpense(widget.expenseId);
      } else {
        await service.rejectExpense(widget.expenseId, reason!);
      }
      await ref.read(groupSyncEngineProvider).refresh(widget.groupId, force: true);
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(approve ? 'Đã đồng thuận' : 'Đã gửi lý do không đồng thuận')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(connectivityStateProvider) == ConnectivityState.online;
    final enabled = online && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: enabled ? () => _decide(approve: false) : null,
                child: const Text('Không đồng thuận'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: enabled ? () => _decide(approve: true) : null,
                child: const Text('Đồng thuận'),
              ),
            ),
          ],
        ),
        if (!online)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Cần kết nối mạng để trả lời',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
      ],
    );
  }
}

/// Hộp thoại nhập lý do không đồng thuận; trả về lý do đã cắt khoảng trắng, hoặc null nếu huỷ.
Future<String?> showRejectReasonDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final reason = controller.text.trim();
        return AlertDialog(
          title: const Text('Không đồng thuận'),
          content: TextField(
            key: const Key('reject-reason-field'),
            controller: controller,
            autofocus: true,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Lý do', hintText: 'VD: Tôi không tham gia bữa này'),
            onChanged: (_) => setState(() {}),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Huỷ')),
            FilledButton(
              onPressed: reason.isEmpty ? null : () => Navigator.of(dialogContext).pop(reason),
              child: const Text('Gửi'),
            ),
          ],
        );
      },
    ),
  ).whenComplete(controller.dispose);
}
```

Nếu dự án dùng `showSnackBarNow` (extension) thay cho `showSnackBar`, đổi theo cho đồng bộ (`grep -rn "showSnackBarNow" lib | head -1` để lấy import).

- [ ] **Bước 3: Chạy** — `flutter test -j 1 test/features/expenses/expense_detail_sheet_test.dart`. Mong đợi: PASS 3 test. `flutter analyze lib test`.
- [ ] **Bước 4: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(mobile): đồng thuận / không đồng thuận khoản chi trong bảng chi tiết`).

---

### Task 9: Mobile — nhãn danh sách, banner nhóm, Chi riêng, nhãn thông báo & nhật ký

**Files:**
- Modify: `mobile/lib/features/groups/presentation/group_detail_screen.dart` (`_ExpenseRow` ô chip ~1109-1116, banner ~278-286)
- Create: `mobile/lib/features/expenses/presentation/approval_chip.dart`
- Create: `mobile/lib/features/expenses/presentation/pending_approval_banner.dart`
- Modify: `mobile/lib/features/debt_book/data/debt_book_service.dart` (`DebtBookExpense.status`), `debt_book/presentation/debt_book_screen.dart` (dòng ~564)
- Modify: `mobile/lib/features/notifications/domain/notification_models.dart:119-133`
- Modify: `mobile/lib/features/groups/presentation/ledger_tab.dart:~160`
- Test: `mobile/test/features/expenses/approval_chip_test.dart` (mới)

- [ ] **Bước 1: Test hỏng**

```dart
// mobile/test/features/expenses/approval_chip_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/presentation/approval_chip.dart';

ExpenseSummary _e(String status, String myDecision) => ExpenseSummary.fromJson({
      'id': 'e', 'title': 't', 'amount': '1', 'paidByMemberId': 'a', 'createdByUserId': 'u',
      'spentAt': '2026-12-11T00:00:00.000Z', 'status': status, 'shares': <dynamic>[],
      'approvals': [{'memberId': 'b', 'decision': myDecision}],
    });

Future<void> _pump(WidgetTester t, ExpenseSummary e) => t.pumpWidget(
      MaterialApp(home: Scaffold(body: ApprovalChip(expense: e, myMemberId: 'b'))),
    );

void main() {
  testWidgets('đang chờ tôi → "Chờ bạn đồng thuận"', (t) async {
    await _pump(t, _e('PENDING_APPROVAL', 'PENDING'));
    expect(find.text('Chờ bạn đồng thuận'), findsOneWidget);
  });

  testWidgets('tôi đã trả lời, người khác còn chờ → "Chờ đồng thuận"', (t) async {
    await _pump(t, _e('PENDING_APPROVAL', 'APPROVED'));
    expect(find.text('Chờ đồng thuận'), findsOneWidget);
  });

  testWidgets('bị từ chối → "Bị từ chối"; ACTIVE → không hiện gì', (t) async {
    await _pump(t, _e('REJECTED', 'REJECTED'));
    expect(find.text('Bị từ chối'), findsOneWidget);
    await _pump(t, _e('ACTIVE', 'APPROVED'));
    expect(find.byType(Text), findsNothing);
  });
}
```

Chạy → FAIL (thiếu file).

- [ ] **Bước 2: Chip**

```dart
// mobile/lib/features/expenses/presentation/approval_chip.dart
import 'package:flutter/material.dart';

import '../data/expenses_service.dart';
import '../domain/expense_approval.dart';

/// Nhãn đồng thuận của một khoản chi trong danh sách; khoản đã đủ đồng thuận không có nhãn.
class ApprovalChip extends StatelessWidget {
  const ApprovalChip({required this.expense, required this.myMemberId, super.key});

  final ExpenseSummary expense;
  final String? myMemberId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (String, Color)? look = switch (expense.status) {
      'REJECTED' => ('Bị từ chối', scheme.error),
      'PENDING_APPROVAL' when awaitsMyDecision(expense, myMemberId) => ('Chờ bạn đồng thuận', scheme.tertiary),
      'PENDING_APPROVAL' => ('Chờ đồng thuận', scheme.onSurfaceVariant),
      _ => null,
    };
    if (look == null) return const SizedBox.shrink();
    final (label, color) = look;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.how_to_vote_outlined, size: 12, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
```

- [ ] **Bước 3: Dòng danh sách nhóm** — `group_detail_screen.dart`, trong `_ExpenseRow` thay khối chip:

```dart
                      if (state != SyncState.synced) ...[
                        const SizedBox(width: 6),
                        SyncChip(state: state),
                      ] else if (item.status == 'LOCKED') ...[
                        const SizedBox(width: 6),
                        const _LockedChip(),
                      ] else if (awaitingApprovalStatuses.contains(item.status)) ...[
                        const SizedBox(width: 6),
                        ApprovalChip(expense: item, myMemberId: myMemberId),
                      ],
```

(import `approval_chip.dart` và `domain/expense_approval.dart`.)

- [ ] **Bước 4: Banner**

```dart
// mobile/lib/features/expenses/presentation/pending_approval_banner.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../domain/expense_approval.dart';

/// "N khoản chi chờ bạn đồng thuận" ở đầu màn nhóm — đọc từ bản lưu trên máy, chỉ báo, không lọc.
class PendingApprovalBanner extends ConsumerWidget {
  const PendingApprovalBanner({required this.groupId, required this.myMemberId, super.key});

  final String groupId;
  final String? myMemberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder(
      stream: ref.read(groupFinanceRepositoryProvider).watchExpenses(groupId, const ExpenseSearchFilter()),
      builder: (context, snapshot) {
        final count = (snapshot.data?.items ?? const [])
            .where((e) => awaitsMyDecision(e.summary, myMemberId))
            .length;
        if (count == 0) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              Icon(Icons.how_to_vote_outlined, color: scheme.onTertiaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$count khoản chi chờ bạn đồng thuận — chạm khoản có nhãn "Chờ bạn đồng thuận" để trả lời',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
```

Kiểm `ExpenseSearchFilter`/`groupFinanceRepositoryProvider`/`watchExpenses` đúng tên và file: `grep -rn "class ExpenseSearchFilter\|groupFinanceRepositoryProvider =" lib`. Sửa import theo kết quả.

Trong `_GroupDetailBody.build`, tính `final myMemberId = group.members.where((m) => m.userId == myUserId).map((m) => m.id).firstOrNull;` và chèn `PendingApprovalBanner(groupId: group.id, myMemberId: myMemberId),` ngay sau `ProvisionalLabel(groupId: group.id),`.

- [ ] **Bước 5: Chi riêng** — `DebtBookExpense` thêm `this.status = 'ACTIVE'` (tham số tuỳ chọn) + `final String status;`; `fromJson` đọc `status: json['status'] as String? ?? 'ACTIVE'`. Ở dòng khoản chi của `debt_book_screen.dart` (chỗ hiện `SyncChip`, ~564): thêm nhánh cuối hiện nhãn khi `item.status == 'REJECTED'` → `'Bị từ chối'` (màu `error`), `item.status == 'PENDING_APPROVAL'` → `'Chờ đồng thuận'` (không phân biệt "chờ bạn" vì DTO Chi riêng không có danh sách đồng thuận). Dùng `Text` cỡ 10, đậm, giống `SyncChip`. Nếu `DebtBookExpense` được dựng từ khoản trong hàng đợi (`local`), lấy `status` từ `local.summary.status`.

- [ ] **Bước 6: Nhãn thông báo & nhật ký**

`notification_models.dart`: comment `(13 loại)` → `(15 loại)`; thêm vào map:

```dart
  'EXPENSE_APPROVED': 'Khoản chi đủ đồng thuận',
  'EXPENSE_REJECTED': 'Khoản chi bị từ chối',
```

`ledger_tab.dart`: thêm sau `'EXPENSE_DELETED'`:

```dart
  'EXPENSE_APPROVED': _EventPresentation(
    icon: Icons.thumb_up_alt_outlined,
    colorOf: (s) => s.primary,
    build: (entry, actor, extra) => (title: 'Đồng thuận khoản chi', description: '$actor đã đồng thuận ${_expenseLabel(entry)}'),
  ),
  'EXPENSE_REJECTED': _EventPresentation(
    icon: Icons.thumb_down_alt_outlined,
    colorOf: (s) => s.error,
    build: (entry, actor, extra) => (title: 'Không đồng thuận khoản chi', description: '$actor không đồng thuận ${_expenseLabel(entry)}'),
  ),
```

Kiểm `_expenseLabel` đọc tiêu đề từ `afterData.title` (Task 3 bước 7 đã ghi `title`, `amount` vào `afterData`): `grep -n "_expenseLabel" -A10 lib/features/groups/presentation/ledger_tab.dart`.

- [ ] **Bước 7: Chạy toàn bộ test mobile** — `flutter test -j 1` và `flutter analyze`. Mong đợi: PASS, không lỗi mới.
- [ ] **Bước 8: Dừng, tóm tắt, hỏi commit** (gợi ý: `feat(mobile): nhãn và banner chờ đồng thuận`).

---

### Task 10: Tài liệu

**Files:**
- `docs/trang-thai-nhom-va-khoan-chi.md` §2.2 (sơ đồ + bảng chuyển trạng thái; bỏ câu "không có đường quay lại" chỉ áp cho LOCKED/DELETED, thêm ACTIVE → PENDING_APPROVAL khi sửa tiền)
- `docs/chuc-nang-he-thong.md` (luồng tạo/sửa khoản chi: thêm bước đồng thuận; dòng ~1007 số loại thông báo 13 → 15)
- `route-authorization-matrix.md` (2 route mới: người cần đồng thuận của khoản chi; tăng tổng số route)

- [ ] **Bước 1:** Sửa 3 file theo spec Mục 3 (vòng đời) và Mục 5.4/5.6.
- [ ] **Bước 2:** Kiểm lại bằng mắt: `git diff docs route-authorization-matrix.md`.
- [ ] **Bước 3: Dừng, tóm tắt, hỏi commit** (gợi ý: `docs: đồng thuận khoản chi`).

---

## Kiểm chứng cuối

- [ ] `backend/`: `npm test`, `npx tsc --noEmit`, (được phép) `npm run test:integration`.
- [ ] `mobile/`: `flutter test -j 1`, `flutter analyze`.
- [ ] Chạy app thật (tuỳ người dùng): A tạo khoản chi chia cho A, B → số dư không đổi, B thấy banner + nhãn; B không đồng thuận kèm lý do → A nhận thông báo; A sửa tiền → B đồng thuận → số dư đổi.
