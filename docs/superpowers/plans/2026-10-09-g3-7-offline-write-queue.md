# G3-7 · Hàng đợi thao tác và đồng bộ — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tạo khoản chi được cả khi ngoại tuyến: lưu vào hàng đợi trên máy trước, hiện ngay với dấu "chờ đồng bộ", tự gửi lên khi có mạng với khóa chống trùng; thao tác bị máy chủ từ chối vì lỗi nghiệp vụ vào hàng đợi chết kèm đề xuất xử lý; nhật ký nhóm xem được ngoại tuyến.

**Architecture:** Backend nhận header `Idempotency-Key` ở `POST /groups/:id/expenses`, ghi khóa vào bảng `idempotency_keys` có sẵn trong cùng transaction, gửi lại cùng khóa thì trả bản cũ. Mobile thêm hai box Hive (`outbox`, `outbox_dead`) không bị `clearAll` xóa; `OutboxStore` bọc chúng bằng một khóa tuần tự; `OutboxSender` gửi theo thứ tự, phân loại lỗi tạm thời / nghiệp vụ; repository của G3-6 ghép dòng hàng đợi vào danh sách và số liệu. Màn tạo khoản chi luôn xếp hàng trước rồi đóng ngay.

**Tech Stack:** NestJS 11 + TypeORM 0.3 + `typeorm-transactional` + Postgres 17 (backend); Flutter + Riverpod 3 + Dio 5 + `hive_ce` (mobile). Không thêm thư viện mới.

**Spec:** `docs/superpowers/specs/2026-10-09-g3-7-offline-write-queue-design.md` (đọc cùng plan này). Nền tảng: `docs/superpowers/specs/2026-10-04-g3-6-offline-read-design.md`, Mục 7.4 và 7.14 của `docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md`.

## Global Constraints

- Tiền luôn là chuỗi số nguyên (MoneyString), cộng trừ bằng `BigInt`; không dùng `double` cho tiền.
- Khóa chống trùng = `localId`, sinh **một lần lúc xếp hàng** bằng `Random.secure` (32 ký tự hex); bộ gửi không bao giờ sinh khóa (QT-23).
- Không có đường nào **tự động** xóa một thao tác khỏi hàng đợi; chỉ gửi thành công hoặc người dùng bấm Xóa / Bỏ.
- Lỗi tạm thời (mất mạng, timeout, 5xx, 429, 401) giữ thao tác trong `outbox`, thử lại không giới hạn; 4xx còn lại → `outbox_dead`.
- Mục trong `outbox_dead` hiện trong danh sách nhưng **không** tính vào số dư, tổng chi tiêu, số khoản chi, tổng tiền lọc.
- Mọi chỗ đọc hàng đợi và bộ gửi chỉ thấy mục có `ownerUserId` = người đang đăng nhập; `clearAll()` không xóa `outbox` / `outbox_dead`.
- Có ở cả hai box (do app bị tắt giữa hai lần ghi) thì coi là **đang chờ**.
- Tạo thanh toán vẫn bắt buộc có mạng (QT-22); sửa / xóa khoản chi **đã đồng bộ** vẫn bắt buộc có mạng.
- Ngoài `mobile/lib/core/offline/storage/` không file nào import Hive.
- Chuỗi giao diện tiếng Việt, đúng nguyên văn trong plan.
- **Commit:** mọi bước "Commit" là **điểm dừng** — tóm tắt thay đổi cho người dùng và chỉ chạy `git commit` khi người dùng đồng ý (quy định trong `CLAUDE.md` của người dùng).

## Trước khi bắt đầu

1. Spec G3-7 và file plan này đang chưa commit trên `main` (cùng vài tài liệu khác của người dùng). Hỏi người dùng có muốn commit chúng trước không — nhánh làm việc chỉ thấy những gì đã commit.
2. Tạo nhánh/worktree `feature/g3-7-offline-write-queue` bằng skill `superpowers:using-git-worktrees`.
3. Kiểm thử tích hợp backend cần Docker: `cd backend && npm run test:db:up`. Không có Docker thì ghi rõ trong báo cáo rằng phần tích hợp chưa chạy, không được khẳng định là đã xanh.
4. Lệnh kiểm tra dùng xuyên suốt: mobile `cd mobile && flutter test <file>` và `flutter analyze`; backend `cd backend && npx jest <file>` (unit) và `npm run test:integration -- <tên file>` (tích hợp).

## Bản đồ file

**Backend**
- Create `backend/src/modules/expenses/entities/idempotency-key.entity.ts` — entity của bảng `idempotency_keys` có sẵn.
- Modify `backend/src/modules/expenses/constants/expense-error-code.constant.ts` — `IDEMPOTENCY_KEY_REUSED`, `INVALID_IDEMPOTENCY_KEY`.
- Modify `backend/src/modules/expenses/expenses.service.ts` — `createExpenseOnce`, tham số khóa trong `createExpense`.
- Modify `backend/src/modules/expenses/expenses.controller.ts` — đọc header, `@ApiHeader`.
- Modify `backend/src/modules/expenses/expenses.module.ts`, `backend/src/test-support/integration-module.ts` — đăng ký entity.
- Create `backend/src/modules/expenses/expense-idempotency.integration.spec.ts`

**Mobile — mới**
- `mobile/lib/core/offline/queue/outbox_store.dart` — `OutboxOp`, `OutboxStore`, `OutboxEditRejected`.
- `mobile/lib/core/offline/sync/outbox_api.dart` — `POST` kèm header khóa.
- `mobile/lib/core/offline/sync/outbox_sender.dart` — `OutboxSender`, `classifySendError`, `expenseChangeFromResponse`, `outboxRetryDelays`.
- `mobile/lib/core/offline/sync/dead_letter_advice.dart` — bảng mã lỗi → thông điệp + hành động.
- `mobile/lib/core/offline/cache/ledger_cache.dart` — `CachedLedger`, `saveLedger`.
- `mobile/lib/features/groups/presentation/queued_expense_sheet.dart` — sheet của dòng chờ / chết.

**Mobile — sửa**
- `mobile/lib/core/offline/storage/local_store.dart`, `hive_local_store.dart` — box mới, `clearAll` chỉ xóa `Boxes.cache`, `ledgerKey`.
- `mobile/lib/core/offline/cache/sync_models.dart` — `SyncState`, `CachedExpense.syncState`.
- `mobile/lib/core/offline/cache/group_finance.dart`, `expense_filter.dart` — bỏ qua mục chết khi tính.
- `mobile/lib/core/offline/cache/repositories.dart` — ghép hàng đợi, `watchHasPending`, `watchLedger`.
- `mobile/lib/core/offline/cache/offline_providers.dart` — provider hàng đợi, bộ gửi, `readCurrentUserId`.
- `mobile/lib/core/offline/cache/network_status.dart` — `isProvisionalProvider` tính cả hàng đợi.
- `mobile/lib/core/offline/cache/group_sync_engine.dart` — `_purge` xóa nhật ký.
- `mobile/lib/core/offline/widgets/offline_shell.dart` — gửi hàng đợi trước khi kéo; dừng hẹn giờ khi xuống nền.
- `mobile/lib/features/auth/presentation/login_screen.dart` — gửi hàng đợi sau đăng nhập.
- `mobile/lib/features/expenses/presentation/create_expense_screen.dart` — xếp hàng, sửa mục chờ / chết, vô hiệu ảnh ngoại tuyến.
- `mobile/lib/core/router/app_router.dart` — tham số `pendingLocalId`, `deadLocalId`.
- `mobile/lib/features/groups/presentation/group_detail_screen.dart` — dòng chờ / chết, vô hiệu sửa khi ngoại tuyến.
- `mobile/lib/features/groups/data/ledger_service.dart`, `presentation/ledger_tab.dart` — lưu và đọc trang nhật ký.
- `mobile/lib/features/balances/presentation/settlement_plan_screen.dart` — sheet yêu cầu kiểm mạng.
- `mobile/test/support/in_memory_local_store.dart`, `offline_fakes.dart` — theo box mới, fake hàng đợi.

---

### Task 1: Backend — `Idempotency-Key` cho tạo khoản chi

**Files:**
- Create: `backend/src/modules/expenses/entities/idempotency-key.entity.ts`
- Modify: `backend/src/modules/expenses/constants/expense-error-code.constant.ts`
- Modify: `backend/src/modules/expenses/expenses.service.ts:36-83` (constructor, `createExpense`), thêm hàm mới
- Modify: `backend/src/modules/expenses/expenses.controller.ts:55-72`
- Modify: `backend/src/modules/expenses/expenses.module.ts`
- Modify: `backend/src/test-support/integration-module.ts:32-40` (`ENTITIES`)
- Test: `backend/src/modules/expenses/expense-idempotency.integration.spec.ts`

**Interfaces:**
- Produces: header `Idempotency-Key` (1–128 ký tự) trên `POST /groups/:id/expenses`; mã lỗi `IDEMPOTENCY_KEY_REUSED` (409), `INVALID_IDEMPOTENCY_KEY` (400). Response gửi lại giống hệt response lần đầu (`ExpenseResponseDto`, 201).
- `ExpensesService.createExpenseOnce(groupId: string, actorUserId: string, dto: CreateExpenseDto, idempotencyKey?: string): Promise<ExpenseResponseDto>`

- [ ] **Step 1: Viết test tích hợp (đỏ)**

```ts
// backend/src/modules/expenses/expense-idempotency.integration.spec.ts
import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { createIntegrationModule, eventually, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto } from './dto/expense.dto';
import { ExpenseEntity } from './entities/expense.entity';
import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';
import { ExpensesService } from './expenses.service';

describe('Idempotency-Key khi tạo khoản chi (QT-23) — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  async function setup() {
    const g = await seedGroup(ds, 2);
    const dto = {
      title: 'Ăn trưa',
      amount: '90000',
      paidByMemberId: g.memberIds[0],
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants: g.memberIds }
    } as CreateExpenseDto;
    return { ...g, dto, key: randomUUID() };
  }

  const countExpenses = (groupId: string) => ds.getRepository(ExpenseEntity).count({ where: { groupId } });
  const countKeys = (key: string) => ds.getRepository(IdempotencyKeyEntity).count({ where: { key } });
  const countCreatedLedger = (expenseId: string) =>
    ds.getRepository(LedgerEntryEntity).count({ where: { targetId: expenseId, action: LedgerEntryType.EXPENSE_CREATED } });

  it('gửi cùng khóa hai lần → một khoản chi, hai lần trả cùng id', async () => {
    const ctx = await setup();
    const first = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    const second = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);

    expect(second.id).toBe(first.id);
    expect(second.amount).toBe('90000');
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it('hai request song song cùng khóa → một khoản chi, một dòng khóa, không có phần chia rác', async () => {
    const ctx = await setup();
    const [a, b] = await Promise.all([
      expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key),
      expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key)
    ]);

    expect(a.id).toBe(b.id);
    expect(await countExpenses(ctx.groupId)).toBe(1);
    expect(await countKeys(ctx.key)).toBe(1);
    const [shares] = await ds.query<{ n: string }[]>(
      `SELECT count(*)::text AS n FROM expense_shares s JOIN expenses e ON e.id = s.expense_id WHERE e.group_id = $1`,
      [ctx.groupId]
    );
    expect(shares.n).toBe('2');
  });

  it('gửi lại cùng khóa không ghi nhật ký lần hai', async () => {
    const ctx = await setup();
    const first = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);

    await eventually(async () => expect(await countCreatedLedger(first.id)).toBe(1));
    await new Promise((resolve) => setTimeout(resolve, 500));
    expect(await countCreatedLedger(first.id)).toBe(1);
  });

  it('khóa đã thuộc người dùng khác → 409 IDEMPOTENCY_KEY_REUSED', async () => {
    const ctx = await setup();
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    const other = { ...ctx.dto, paidByMemberId: ctx.memberIds[1] } as CreateExpenseDto;

    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[1], other, ctx.key)).rejects.toMatchObject({
      errorCode: 'IDEMPOTENCY_KEY_REUSED'
    });
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it('không gửi khóa → hành vi như cũ: gửi hai lần ra hai khoản chi', async () => {
    const ctx = await setup();
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto);
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto);
    expect(await countExpenses(ctx.groupId)).toBe(2);
  });

  it('bị từ chối (GROUP_ARCHIVED) thì không để lại dòng khóa; gửi lại cùng khóa sau đó tạo được', async () => {
    const ctx = await setup();
    jest
      .spyOn(moduleRef.get(GroupsService), 'assertGroupWritable')
      .mockRejectedValueOnce(new BusinessException('GROUP_ARCHIVED', 'Nhóm đã lưu trữ, không thể chỉnh sửa'));

    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key)).rejects.toMatchObject({
      errorCode: 'GROUP_ARCHIVED'
    });
    expect(await countKeys(ctx.key)).toBe(0);

    const created = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    expect(created.id).toBeDefined();
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it.each(['', 'x'.repeat(129)])('khóa sai độ dài (%#) → 400 INVALID_IDEMPOTENCY_KEY', async (key) => {
    const ctx = await setup();
    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, key)).rejects.toMatchObject({
      errorCode: 'INVALID_IDEMPOTENCY_KEY'
    });
  });
});
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd backend && npm run test:db:up && npm run test:integration -- expense-idempotency`
Expected: FAIL — không tìm thấy module `./entities/idempotency-key.entity`.

- [ ] **Step 3: Entity, mã lỗi, đăng ký entity**

```ts
// backend/src/modules/expenses/entities/idempotency-key.entity.ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/** Bảng có sẵn từ migration `CreateIdempotencyKeys1757700015000` (QT-23). */
@Entity('idempotency_keys')
export class IdempotencyKeyEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 128 })
  key: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ name: 'target_type', type: 'varchar', length: 50 })
  targetType: string;

  @Column({ name: 'target_id', type: 'uuid', nullable: true })
  targetId: string | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
```

Trong `expense-error-code.constant.ts`, thêm hai dòng vào object `ExpenseErrorCode` (sau `INVALID_CATEGORY`):

```ts
  INVALID_CATEGORY: 'INVALID_CATEGORY',
  IDEMPOTENCY_KEY_REUSED: 'IDEMPOTENCY_KEY_REUSED',
  INVALID_IDEMPOTENCY_KEY: 'INVALID_IDEMPOTENCY_KEY'
```

Trong `expenses.module.ts`: import `IdempotencyKeyEntity` và đổi dòng `forFeature` thành
`TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity, ExpenseCategoryEntity, IdempotencyKeyEntity]),`.

Trong `src/test-support/integration-module.ts`: import `IdempotencyKeyEntity` từ `src/modules/expenses/entities/idempotency-key.entity` và thêm vào cuối mảng `ENTITIES`.

- [ ] **Step 4: Logic trong service**

Trong `expenses.service.ts`:
- Đổi import typeorm thành `import { Brackets, Not, QueryFailedError, Repository } from 'typeorm';` và thêm `import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';`.
- Thêm vào constructor (sau `categoryRepo`):

```ts
    @InjectRepository(IdempotencyKeyEntity) private readonly idempotencyRepo: Repository<IdempotencyKeyEntity>,
```

- Thêm hàm công khai ngay trên `createExpense`:

```ts
  /**
   * Tạo khoản chi, chống ghi trùng theo `Idempotency-Key` (QT-23): gửi lại cùng khóa
   * thì trả khoản chi đã tạo lần trước. Chạy NGOÀI transaction để bắt được lỗi 23505
   * của request chạy đua — transaction đã hỏng thì không truy vấn tiếp được.
   */
  async createExpenseOnce(
    groupId: string,
    actorUserId: string,
    dto: CreateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    if (idempotencyKey === undefined) return this.createExpense(groupId, actorUserId, dto);
    if (idempotencyKey.length === 0 || idempotencyKey.length > 128) {
      throw new BusinessException(ExpenseErrorCode.INVALID_IDEMPOTENCY_KEY, 'Idempotency-Key phải dài từ 1 đến 128 ký tự');
    }
    try {
      return await this.createExpense(groupId, actorUserId, dto, idempotencyKey);
    } catch (error) {
      if (!this.isIdempotencyKeyConflict(error)) throw error;
      const replay = await this.findIdempotentResult(idempotencyKey, actorUserId);
      if (!replay) throw error;
      return replay;
    }
  }
```

- Đổi chữ ký `createExpense` và thêm hai đoạn (giữ nguyên phần còn lại):

```ts
  @Transactional()
  async createExpense(
    groupId: string,
    actorUserId: string,
    dto: CreateExpenseDto,
    idempotencyKey?: string
  ): Promise<ExpenseResponseDto> {
    // Gửi lại một thao tác đã ghi: trả bản cũ trước mọi kiểm tra — nhóm có bị lưu trữ sau đó
    // thì khoản chi vẫn đã tồn tại; không ghi nhật ký, không gửi thông báo lần hai.
    if (idempotencyKey) {
      const replay = await this.findIdempotentResult(idempotencyKey, actorUserId);
      if (replay) return replay;
    }
    await this.groupsService.assertGroupWritable(groupId);
    // ... giữ nguyên tới dòng `const shareEntities = await this.saveShares(expense.id, shares);`

    // Ghi khóa TRƯỚC nhật ký/thông báo: request chạy đua vi phạm UNIQUE ở đây và rollback
    // cả khoản chi lẫn phần chia của nó, không kịp đăng ký nhật ký.
    if (idempotencyKey) {
      await this.idempotencyRepo.insert({
        key: idempotencyKey,
        userId: actorUserId,
        targetType: 'EXPENSE',
        targetId: expense.id
      });
    }

    this.ledgerService.appendAfterCommit({
    // ... giữ nguyên phần còn lại
```

- Thêm hai hàm private (cạnh `toResponse`):

```ts
  private async findIdempotentResult(key: string, userId: string): Promise<ExpenseResponseDto | null> {
    const row = await this.idempotencyRepo.findOne({ where: { key } });
    if (!row) return null;
    if (row.userId !== userId || row.targetType !== 'EXPENSE' || !row.targetId) {
      throw new BusinessException(
        ExpenseErrorCode.IDEMPOTENCY_KEY_REUSED,
        'Khóa chống trùng đã được dùng cho một thao tác khác',
        HttpStatus.CONFLICT
      );
    }
    const expense = await this.expenseRepo.findOneOrFail({ where: { id: row.targetId }, relations: ['shares'] });
    return this.toResponse(expense, expense.shares ?? []);
  }

  private isIdempotencyKeyConflict(error: unknown): boolean {
    if (!(error instanceof QueryFailedError)) return false;
    const driver = error.driverError as { code?: string; constraint?: string } | undefined;
    return driver?.code === '23505' && driver.constraint === 'UQ_idempotency_keys_key';
  }
```

- [ ] **Step 5: Controller + Swagger**

Trong `expenses.controller.ts`: thêm `Headers` vào import `@nestjs/common`, thêm `ApiHeader` vào import `@nestjs/swagger`. Sửa handler:

```ts
  @Post('groups/:id/expenses')
  @UseGuards(GroupMembershipGuard)
  @ApiHeader({
    name: 'Idempotency-Key',
    required: false,
    description:
      'Khóa chống trùng (QT-23), 1–128 ký tự, do thiết bị sinh lúc xếp hàng thao tác. Gửi lại cùng khóa thì trả khoản chi đã tạo lần trước, không ghi thêm. Khóa đã thuộc người dùng khác → 409 IDEMPOTENCY_KEY_REUSED.'
  })
  @SwaggerDoc({ /* giữ nguyên */ })
  createExpense(
    @CurrentMembership() membership: GroupMemberEntity,
    @CurrentUser() user: UserEntity,
    @Body() dto: CreateExpenseDto,
    @Headers('idempotency-key') idempotencyKey: string | undefined
  ) {
    return this.expensesService.createExpenseOnce(membership.groupId, user.id, dto, idempotencyKey);
  }
```

- [ ] **Step 6: Chạy test tích hợp và unit**

Run: `cd backend && npm run test:integration -- expense-idempotency`
Expected: PASS 8 ca.
Run: `cd backend && npm test && npm run lint`
Expected: PASS, không lỗi lint (settlements.service.spec dùng `useValue` nên không bị ảnh hưởng bởi constructor mới).

- [ ] **Step 7: Commit (điểm dừng — hỏi người dùng)**

```bash
git add backend/src/modules/expenses backend/src/test-support/integration-module.ts
git commit -m "feat(expenses): accept Idempotency-Key on expense creation (QT-23)"
```

---

### Task 2: Kho cục bộ — box hàng đợi, `clearAll` giữ hàng đợi, key nhật ký

**Files:**
- Modify: `mobile/lib/core/offline/storage/local_store.dart:3-32`
- Modify: `mobile/lib/core/offline/storage/hive_local_store.dart:70-75`
- Modify: `mobile/test/support/in_memory_local_store.dart:41-47`
- Test: `mobile/test/core/offline/local_store_contract_test.dart`

**Interfaces:**
- Produces: `Boxes.outbox = 'outbox'`, `Boxes.outboxDead = 'outbox_dead'`, `Boxes.cache` (4 box bản sao), `Boxes.all` (6 box), `Boxes.ledgerKey(groupId) => 'ledger|$groupId'`. `LocalStore.clearAll()` chỉ xóa `Boxes.cache`.

- [ ] **Step 1: Sửa test hợp đồng (đỏ)**

Trong `local_store_contract_test.dart`, thay test `'clearAll xóa sạch mọi box'` bằng hai test:

```dart
    test('clearAll xóa sạch các box bản sao', () async {
      for (final box in Boxes.cache) {
        await store.putAll(box, {
          'k': {'v': 1},
        });
      }
      await store.clearAll();
      for (final box in Boxes.cache) {
        expect(await store.get(box, 'k'), isNull);
      }
    });

    test('clearAll giữ nguyên hàng đợi và hàng đợi chết', () async {
      await store.putAll(Boxes.outbox, {
        'a': {'v': 1},
      });
      await store.putAll(Boxes.outboxDead, {
        'b': {'v': 2},
      });
      await store.clearAll();
      expect(await store.get(Boxes.outbox, 'a'), {'v': 1});
      expect(await store.get(Boxes.outboxDead, 'b'), {'v': 2});
    });

    test('getByPrefix với tiền tố rỗng trả mọi mục của box', () async {
      await store.putAll(Boxes.outbox, {
        'a': {'v': 1},
        'b': {'v': 2},
      });
      expect((await store.getByPrefix(Boxes.outbox, '')).length, 2);
    });
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/local_store_contract_test.dart`
Expected: FAIL — `Boxes.cache` / `Boxes.outbox` không tồn tại.

- [ ] **Step 3: Cài đặt**

`local_store.dart` — đổi doc của lớp và `clearAll`, thay khối `Boxes`:

```dart
/// Kho cục bộ dạng key → JSON map. Dữ liệu theo nhóm dùng key có tiền tố `<groupId>|`.
abstract class LocalStore {
  Future<Map<String, dynamic>?> get(String box, String key);
  Future<List<Map<String, dynamic>>> getByPrefix(String box, String prefix);
  Future<void> putAll(String box, Map<String, Map<String, dynamic>> entries);
  Future<void> deleteAll(String box, Iterable<String> keys);
  Future<void> deleteByPrefix(String box, String prefix);

  /// Xóa mọi box trong [Boxes.cache] (đổi phiên đăng nhập). Hàng đợi giữ nguyên: khoản chi
  /// chưa gửi phải sống qua đăng xuất, và mỗi mục đã mang `ownerUserId` (spec G3-7, quyết định 6).
  Future<void> clearAll();

  /// Phát một sự kiện mỗi khi bất kỳ box nào trong [boxes] thay đổi.
  Stream<void> watch(List<String> boxes);
}

abstract final class Boxes {
  static const groups = 'groups';
  static const expenses = 'expenses';
  static const settlements = 'settlements';
  static const syncMeta = 'sync_meta';

  /// Hàng đợi thao tác chờ gửi và hàng đợi chết (G3-7). Key là `localId`.
  static const outbox = 'outbox';
  static const outboxDead = 'outbox_dead';

  /// Bản sao dữ liệu máy chủ — phần `clearAll` xóa.
  static const cache = [groups, expenses, settlements, syncMeta];
  static const all = [...cache, outbox, outboxDead];

  static String itemKey(String groupId, String id) => '$groupId|$id';
  static String groupPrefix(String groupId) => '$groupId|';

  static const listKey = 'list';
  static String detailKey(String groupId) => 'detail|$groupId';

  /// Trang nhật ký mới nhất của nhóm, trong box `groups`.
  static String ledgerKey(String groupId) => 'ledger|$groupId';

  /// Key trong `sync_meta` cho mốc đồng bộ của danh sách nhóm.
  static const groupsMetaKey = '__groups__';
}
```

`hive_local_store.dart` — `clearAll`:

```dart
  @override
  Future<void> clearAll() async {
    for (final name in Boxes.cache) {
      await _box(name).clear();
    }
  }
```

`test/support/in_memory_local_store.dart` — `clearAll`:

```dart
  @override
  Future<void> clearAll() async {
    for (final box in Boxes.cache) {
      _data[box]!.clear();
      _changes.add(box);
    }
  }
```

- [ ] **Step 4: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/core/offline/local_store_contract_test.dart && flutter analyze`
Expected: PASS cả hai cài đặt; analyze không lỗi.

- [ ] **Step 5: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/storage mobile/test/support/in_memory_local_store.dart mobile/test/core/offline/local_store_contract_test.dart
git commit -m "feat(offline): add outbox boxes that survive clearAll"
```

---

### Task 3: `OutboxStore` — hàng đợi trên đĩa với khóa tuần tự

**Files:**
- Create: `mobile/lib/core/offline/queue/outbox_store.dart`
- Test: `mobile/test/core/offline/outbox_store_test.dart`

**Interfaces:**
- Consumes: `LocalStore`, `Boxes.outbox`, `Boxes.outboxDead`, `mergeChanges` (Task 2 / G3-6).
- Produces:
  - `class OutboxOp` — `localId, op, groupId, ownerUserId, createdAt (UTC), body, preview, errorStatus?, errorCode?, errorMessage?, deadAt?`; `bool get isDead`; `toJson()`, `OutboxOp.fromJson`; `static const createExpense = 'CREATE_EXPENSE'`.
  - `class OutboxEditRejected implements Exception` — `message` = `'Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.'`.
  - `class OutboxStore(LocalStore store, {Random? random, DateTime Function()? clock})`:
    - `Future<String> enqueueCreate({required String groupId, required String ownerUserId, required Map<String, dynamic> body, required Map<String, dynamic> preview})`
    - `Future<List<OutboxOp>> pending(String ownerUserId, {String? groupId})`, `Future<List<OutboxOp>> dead(String ownerUserId, {String? groupId})` — đã sắp theo `createdAt`, `localId`.
    - `Future<OutboxOp?> find(String localId)`
    - `Future<void> updatePending(String localId, {required Map<String, dynamic> body, required Map<String, dynamic> preview})` — ném `OutboxEditRejected`.
    - `Future<void> remove(String localId)` — ném `OutboxEditRejected` khi đang gửi.
    - `Future<void> revive(String localId, {Map<String, dynamic>? body, Map<String, dynamic>? preview})`
    - `Future<OutboxOp?> beginSend(String ownerUserId)`, `Future<void> completeSend(String localId)`, `Future<void> abortSend(String localId)`, `Future<void> markDead(String localId, {required int status, required String code, required String message})`
    - `bool isSending(String localId)`, `Stream<void> watch()`

- [ ] **Step 1: Viết test (đỏ)**

```dart
// mobile/test/core/offline/outbox_store_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';

import '../../support/in_memory_local_store.dart';

Map<String, dynamic> _body(String title) => {
      'title': title,
      'amount': '100000',
      'paidByMemberId': 'm1',
      'spentAt': '2026-10-09T05:00:00.000Z',
      'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
    };

Map<String, dynamic> _preview(String title) => {
      'title': title,
      'description': null,
      'amount': '100000',
      'paidByMemberId': 'm1',
      'spentAt': '2026-10-09T05:00:00.000Z',
      'shares': [
        {'groupMemberId': 'm1', 'amount': '50000'},
        {'groupMemberId': 'm2', 'amount': '50000'},
      ],
    };

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  var tick = 0;

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = OutboxStore(store, random: Random(1), clock: () => DateTime.utc(2026, 10, 9, 0, 0, tick++));
  });

  Future<String> enqueue(String title, {String owner = 'u1', String groupId = 'g1'}) =>
      outbox.enqueueCreate(groupId: groupId, ownerUserId: owner, body: _body(title), preview: _preview(title));

  test('khóa chống trùng sinh lúc xếp hàng: 32 ký tự hex, đọc lại nhiều lần vẫn là một', () async {
    final id = await enqueue('Ăn trưa');
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    final a = (await outbox.pending('u1')).single;
    final b = (await outbox.pending('u1')).single;
    expect(a.localId, id);
    expect(b.localId, id);
  });

  test('preview được chuẩn hóa: id = localId, người tạo = chủ hàng đợi, ACTIVE', () async {
    final id = await enqueue('Ăn trưa');
    final op = (await outbox.pending('u1')).single;
    expect(op.preview['id'], id);
    expect(op.preview['createdByUserId'], 'u1');
    expect(op.preview['status'], 'ACTIVE');
    expect(op.op, OutboxOp.createExpense);
  });

  test('pending sắp theo thời điểm tạo và chỉ trả mục của đúng chủ, đúng nhóm', () async {
    await enqueue('A');
    await enqueue('B', owner: 'u2');
    await enqueue('C', groupId: 'g2');
    await enqueue('D');
    expect((await outbox.pending('u1')).map((o) => o.body['title']), ['A', 'C', 'D']);
    expect((await outbox.pending('u1', groupId: 'g1')).map((o) => o.body['title']), ['A', 'D']);
    expect((await outbox.pending('u2')).map((o) => o.body['title']), ['B']);
  });

  test('updatePending giữ localId và createdAt, chỉ đổi body và preview', () async {
    final id = await enqueue('Cũ');
    final before = (await outbox.pending('u1')).single;
    await outbox.updatePending(id, body: _body('Mới'), preview: _preview('Mới'));
    final after = (await outbox.pending('u1')).single;
    expect(after.localId, id);
    expect(after.createdAt, before.createdAt);
    expect(after.body['title'], 'Mới');
    expect(after.preview['title'], 'Mới');
    expect(after.preview['id'], id);
  });

  test('đang gửi thì không sửa, không xóa được', () async {
    final id = await enqueue('A');
    final sending = await outbox.beginSend('u1');
    expect(sending!.localId, id);
    expect(outbox.isSending(id), isTrue);
    await expectLater(outbox.updatePending(id, body: _body('B'), preview: _preview('B')), throwsA(isA<OutboxEditRejected>()));
    await expectLater(outbox.remove(id), throwsA(isA<OutboxEditRejected>()));
  });

  test('đã gửi xong (không còn trong hàng đợi) thì sửa bị từ chối', () async {
    final id = await enqueue('A');
    await outbox.beginSend('u1');
    await outbox.completeSend(id);
    await expectLater(outbox.updatePending(id, body: _body('B'), preview: _preview('B')), throwsA(isA<OutboxEditRejected>()));
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('beginSend không trả lại mục đang gửi; abortSend trả nó về hàng chờ', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    expect((await outbox.beginSend('u1'))!.localId, a);
    expect((await outbox.beginSend('u1'))!.localId, b);
    expect(await outbox.beginSend('u1'), isNull);
    await outbox.abortSend(a);
    expect(outbox.isSending(a), isFalse);
    expect((await outbox.beginSend('u1'))!.localId, a);
  });

  test('markDead chuyển sang hàng đợi chết kèm mã lỗi; revive trả về hàng chờ cùng khóa', () async {
    final id = await enqueue('A');
    await outbox.beginSend('u1');
    await outbox.markDead(id, status: 400, code: 'GROUP_ARCHIVED', message: 'Nhóm đã lưu trữ');
    expect(await outbox.pending('u1'), isEmpty);
    final dead = (await outbox.dead('u1')).single;
    expect(dead.isDead, isTrue);
    expect(dead.errorCode, 'GROUP_ARCHIVED');
    expect(dead.errorStatus, 400);
    expect(outbox.isSending(id), isFalse);

    await outbox.revive(id, body: _body('Sửa'), preview: _preview('Sửa'));
    expect(await outbox.dead('u1'), isEmpty);
    final alive = (await outbox.pending('u1')).single;
    expect(alive.localId, id);
    expect(alive.isDead, isFalse);
    expect(alive.errorCode, isNull);
    expect(alive.body['title'], 'Sửa');
  });

  test('remove xóa ở cả hai box', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    await outbox.beginSend('u1');
    await outbox.markDead(a, status: 403, code: 'FORBIDDEN', message: 'x');
    await outbox.remove(a);
    await outbox.remove(b);
    expect(await outbox.pending('u1'), isEmpty);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('có ở cả hai box (app tắt giữa hai lần ghi) thì coi là đang chờ', () async {
    final id = await enqueue('A');
    final json = (await outbox.pending('u1')).single.toJson();
    await store.putAll(Boxes.outboxDead, {id: {...json, 'deadAt': '2026-10-09T00:00:00.000Z', 'errorCode': 'X'}});
    expect((await outbox.pending('u1')).single.localId, id);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('tài khoản khác đăng nhập: không thấy mục của người trước, mục vẫn còn trên đĩa', () async {
    await enqueue('Của A', owner: 'uA');
    await store.clearAll();
    expect(await outbox.pending('uB'), isEmpty);
    expect((await outbox.pending('uA')).single.body['title'], 'Của A');
  });

  test('watch phát khi hàng đợi đổi và khi trạng thái đang gửi đổi', () async {
    final id = await enqueue('A');
    final events = <void>[];
    final sub = outbox.watch().listen(events.add);
    await outbox.beginSend('u1');
    await outbox.abortSend(id);
    await outbox.remove(id);
    await pumpEventQueue();
    await sub.cancel();
    expect(events.length, greaterThanOrEqualTo(3));
  });
}
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/outbox_store_test.dart`
Expected: FAIL — `outbox_store.dart` không tồn tại.

- [ ] **Step 3: Cài đặt**

```dart
// mobile/lib/core/offline/queue/outbox_store.dart
import 'dart:async';
import 'dart:math';

import '../storage/local_store.dart';

/// Một thao tác trong hàng đợi (spec G3-7, Mục 4.1). `localId` sinh lúc xếp hàng và
/// đồng thời là `Idempotency-Key` (QT-23) — bộ gửi không bao giờ sinh khóa mới.
class OutboxOp {
  const OutboxOp({
    required this.localId,
    required this.op,
    required this.groupId,
    required this.ownerUserId,
    required this.createdAt,
    required this.body,
    required this.preview,
    this.errorStatus,
    this.errorCode,
    this.errorMessage,
    this.deadAt,
  });

  static const createExpense = 'CREATE_EXPENSE';

  final String localId;
  final String op;
  final String groupId;
  final String ownerUserId;
  final DateTime createdAt;

  /// Đúng request body gửi lên máy chủ.
  final Map<String, dynamic> body;

  /// Dạng `ExpenseChange` (id = localId) để hiện trong danh sách và tính số dư tạm.
  final Map<String, dynamic> preview;

  final int? errorStatus;
  final String? errorCode;
  final String? errorMessage;
  final DateTime? deadAt;

  bool get isDead => deadAt != null;

  OutboxOp _alive({Map<String, dynamic>? body, Map<String, dynamic>? preview}) => OutboxOp(
        localId: localId,
        op: op,
        groupId: groupId,
        ownerUserId: ownerUserId,
        createdAt: createdAt,
        body: body ?? this.body,
        preview: preview ?? this.preview,
      );

  OutboxOp _dead({required int status, required String code, required String message, required DateTime at}) =>
      OutboxOp(
        localId: localId,
        op: op,
        groupId: groupId,
        ownerUserId: ownerUserId,
        createdAt: createdAt,
        body: body,
        preview: preview,
        errorStatus: status,
        errorCode: code,
        errorMessage: message,
        deadAt: at,
      );

  Map<String, dynamic> toJson() => {
        'localId': localId,
        'op': op,
        'groupId': groupId,
        'ownerUserId': ownerUserId,
        'createdAt': createdAt.toIso8601String(),
        'body': body,
        'preview': preview,
        'errorStatus': errorStatus,
        'errorCode': errorCode,
        'errorMessage': errorMessage,
        'deadAt': deadAt?.toIso8601String(),
      };

  factory OutboxOp.fromJson(Map<String, dynamic> json) => OutboxOp(
        localId: json['localId'] as String,
        op: json['op'] as String,
        groupId: json['groupId'] as String,
        ownerUserId: json['ownerUserId'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        body: json['body'] as Map<String, dynamic>,
        preview: json['preview'] as Map<String, dynamic>,
        errorStatus: json['errorStatus'] as int?,
        errorCode: json['errorCode'] as String?,
        errorMessage: json['errorMessage'] as String?,
        deadAt: json['deadAt'] == null ? null : DateTime.parse(json['deadAt'] as String),
      );
}

int _byCreation(OutboxOp a, OutboxOp b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime != 0 ? byTime : a.localId.compareTo(b.localId);
}

/// Sửa / xóa một thao tác đang được gửi hoặc vừa gửi xong (spec Mục 4.2).
class OutboxEditRejected implements Exception {
  const OutboxEditRejected();

  String get message => 'Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.';

  @override
  String toString() => message;
}

/// Hàng đợi trên đĩa (`outbox`) và hàng đợi chết (`outbox_dead`). Mọi thao tác đọc-ghi
/// chạy nối tiếp qua một khóa: chặn ca người dùng lưu bản sửa đúng lúc bộ gửi đang gửi bản cũ.
class OutboxStore {
  OutboxStore(this._store, {Random? random, DateTime Function()? clock})
      : _random = random ?? Random.secure(),
        _clock = clock ?? DateTime.now;

  final LocalStore _store;
  final Random _random;
  final DateTime Function() _clock;

  /// "Đang gửi" chỉ giữ trong bộ nhớ: app tắt giữa lúc gửi thì lần sau gửi lại cùng khóa.
  final _sending = <String>{};
  final _sendingChanges = StreamController<void>.broadcast();
  Future<void> _tail = Future.value();

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  String _newLocalId() =>
      [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  Map<String, dynamic> _normalize(Map<String, dynamic> preview, String localId, String ownerUserId) =>
      {...preview, 'id': localId, 'createdByUserId': ownerUserId, 'status': 'ACTIVE'};

  bool isSending(String localId) => _sending.contains(localId);

  Stream<void> watch() =>
      mergeChanges([_store.watch(const [Boxes.outbox, Boxes.outboxDead]), _sendingChanges.stream]);

  Future<List<OutboxOp>> _read(String box, String ownerUserId, String? groupId) async =>
      (await _store.getByPrefix(box, ''))
          .map(OutboxOp.fromJson)
          .where((o) => o.ownerUserId == ownerUserId && (groupId == null || o.groupId == groupId))
          .toList()
        ..sort(_byCreation);

  Future<List<OutboxOp>> pending(String ownerUserId, {String? groupId}) => _read(Boxes.outbox, ownerUserId, groupId);

  /// Mục có ở cả hai box (app tắt giữa hai lần ghi) được coi là đang chờ.
  Future<List<OutboxOp>> dead(String ownerUserId, {String? groupId}) async {
    final waiting = {for (final o in await pending(ownerUserId, groupId: groupId)) o.localId};
    return (await _read(Boxes.outboxDead, ownerUserId, groupId)).where((o) => !waiting.contains(o.localId)).toList();
  }

  Future<OutboxOp?> find(String localId) async {
    final json = await _store.get(Boxes.outbox, localId) ?? await _store.get(Boxes.outboxDead, localId);
    return json == null ? null : OutboxOp.fromJson(json);
  }

  Future<String> enqueueCreate({
    required String groupId,
    required String ownerUserId,
    required Map<String, dynamic> body,
    required Map<String, dynamic> preview,
  }) =>
      _locked(() async {
        final localId = _newLocalId();
        final op = OutboxOp(
          localId: localId,
          op: OutboxOp.createExpense,
          groupId: groupId,
          ownerUserId: ownerUserId,
          createdAt: _clock().toUtc(),
          body: body,
          preview: _normalize(preview, localId, ownerUserId),
        );
        await _store.putAll(Boxes.outbox, {localId: op.toJson()});
        return localId;
      });

  Future<void> updatePending(String localId, {required Map<String, dynamic> body, required Map<String, dynamic> preview}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json == null || _sending.contains(localId)) throw const OutboxEditRejected();
        final op = OutboxOp.fromJson(json);
        await _store.putAll(Boxes.outbox, {
          localId: op._alive(body: body, preview: _normalize(preview, localId, op.ownerUserId)).toJson(),
        });
      });

  Future<void> remove(String localId) => _locked(() async {
        if (_sending.contains(localId)) throw const OutboxEditRejected();
        await _store.deleteAll(Boxes.outbox, [localId]);
        await _store.deleteAll(Boxes.outboxDead, [localId]);
      });

  /// Đưa mục chết về hàng chờ, giữ `localId` — máy chủ chưa ghi gì nên dùng lại khóa vẫn an toàn.
  /// Ghi vào `outbox` trước rồi mới xóa khỏi `outbox_dead`: tắt app giữa chừng thì mục vẫn còn.
  Future<void> revive(String localId, {Map<String, dynamic>? body, Map<String, dynamic>? preview}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outboxDead, localId);
        if (json == null) return;
        final op = OutboxOp.fromJson(json);
        final alive = op._alive(
          body: body,
          preview: preview == null ? null : _normalize(preview, localId, op.ownerUserId),
        );
        await _store.putAll(Boxes.outbox, {localId: alive.toJson()});
        await _store.deleteAll(Boxes.outboxDead, [localId]);
      });

  /// Thao tác kế tiếp để gửi, đã đánh dấu "đang gửi" TRƯỚC khi trả về (spec Mục 4.2).
  Future<OutboxOp?> beginSend(String ownerUserId) => _locked(() async {
        for (final op in await pending(ownerUserId)) {
          if (_sending.add(op.localId)) {
            _sendingChanges.add(null);
            return op;
          }
        }
        return null;
      });

  Future<void> completeSend(String localId) => _locked(() async {
        await _store.deleteAll(Boxes.outbox, [localId]);
        await _store.deleteAll(Boxes.outboxDead, [localId]);
        _release(localId);
      });

  Future<void> abortSend(String localId) => _locked(() async => _release(localId));

  Future<void> markDead(String localId, {required int status, required String code, required String message}) =>
      _locked(() async {
        final json = await _store.get(Boxes.outbox, localId);
        if (json != null) {
          final dead = OutboxOp.fromJson(json)._dead(status: status, code: code, message: message, at: _clock().toUtc());
          await _store.putAll(Boxes.outboxDead, {localId: dead.toJson()});
          await _store.deleteAll(Boxes.outbox, [localId]);
        }
        _release(localId);
      });

  void _release(String localId) {
    if (_sending.remove(localId)) _sendingChanges.add(null);
  }
}
```

- [ ] **Step 4: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/core/offline/outbox_store_test.dart && flutter analyze`
Expected: PASS 12 ca; analyze không lỗi.

- [ ] **Step 5: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/queue mobile/test/core/offline/outbox_store_test.dart
git commit -m "feat(offline): add disk-backed outbox store with serialized access"
```

---

### Task 4: Ghép hàng đợi vào danh sách và số liệu

**Files:**
- Modify: `mobile/lib/core/offline/cache/sync_models.dart:3-12`
- Modify: `mobile/lib/core/offline/cache/group_finance.dart:15-17,77`
- Modify: `mobile/lib/core/offline/cache/expense_filter.dart` (`sumAmounts`)
- Modify: `mobile/lib/core/offline/cache/repositories.dart`
- Modify: `mobile/lib/core/offline/cache/offline_providers.dart`
- Modify: `mobile/lib/core/offline/cache/network_status.dart:138-143`
- Test: `mobile/test/core/offline/outbox_read_test.dart` (mới), `mobile/test/core/offline/group_sync_engine_test.dart`

**Interfaces:**
- Consumes: `OutboxStore.pending/dead/isSending/watch` (Task 3).
- Produces:
  - `enum SyncState { synced, pending, sending, dead }`; `CachedExpense({summary, description, syncState = SyncState.synced})`, `bool get counts`, `CachedExpense.fromJson(json, {SyncState syncState})`.
  - `GroupFinanceRepository(LocalStore store, {OutboxStore? outbox, Future<String?> Function()? currentUserId})`; thêm `Stream<bool> watchHasPending(String groupId)`.
  - `FilteredExpenses.totalCount` chỉ đếm dòng `counts`.
  - Providers: `readCurrentUserId(Ref ref) → Future<String?>`, `outboxStoreProvider`, `hasPendingOutboxProvider(groupId)`.

- [ ] **Step 1: Viết test (đỏ)**

```dart
// mobile/test/core/offline/outbox_read_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_finance.dart';
import 'package:group_expense/core/offline/cache/repositories.dart';
import 'package:group_expense/core/offline/cache/sync_models.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/search/data/expense_search_service.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

Future<String> _enqueue(OutboxStore outbox, String title, {String owner = 'u1', String amount = '100000'}) =>
    outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: owner,
      body: {'title': title, 'amount': amount},
      preview: {
        'title': title,
        'description': null,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'shares': [
          {'groupMemberId': 'm2', 'amount': amount},
        ],
      },
    );

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late GroupFinanceRepository repo;

  setUp(() async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    repo = GroupFinanceRepository(store, outbox: outbox, currentUserId: () async => 'u1');
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail().toJson()});
    await store.putAll(Boxes.expenses, {
      Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Đã đồng bộ', paidBy: 'm1', amount: '30000', shares: {'m2': '30000'}),
    });
  });

  test('danh sách ghép dòng đã đồng bộ, dòng chờ và dòng chết, mỗi dòng mang trạng thái', () async {
    await _enqueue(outbox, 'Chờ gửi');
    final deadId = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(deadId, status: 400, code: 'GROUP_ARCHIVED', message: 'x');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    final states = {for (final e in result.items) e.summary.title: e.syncState};
    expect(states, {
      'Đã đồng bộ': SyncState.synced,
      'Chờ gửi': SyncState.pending,
      'Bị từ chối': SyncState.dead,
    });
  });

  test('tổng tiền và số dòng không tính mục chết', () async {
    final a = await _enqueue(outbox, 'A', amount: '20000');
    await _enqueue(outbox, 'B', amount: '50000');
    await outbox.markDead(a, status: 400, code: 'INVALID_SPLIT', message: 'x');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.length, 3);
    expect(result.totalCount, 2);
    expect(result.totalAmount, '80000'); // 30000 + 50000
  });

  test('số dư và tổng chi tiêu cộng mục chờ, bỏ mục chết', () async {
    final a = await _enqueue(outbox, 'A', amount: '20000');
    await _enqueue(outbox, 'B', amount: '50000');
    await outbox.markDead(a, status: 400, code: 'X', message: 'x');
    final finance = await repo.watchFinance('g1').first;
    expect(finance.totalSpent, '80000');
    expect(finance.expenseCount, 2);
    expect(finance.balances['m1'], '80000');
    expect(finance.balances['m2'], '-80000');
  });

  test('dòng đang gửi mang trạng thái sending', () async {
    final id = await _enqueue(outbox, 'A');
    await outbox.beginSend('u1');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.firstWhere((e) => e.summary.id == id).syncState, SyncState.sending);
  });

  test('không thấy mục của tài khoản khác', () async {
    await _enqueue(outbox, 'Của người khác', owner: 'u2');
    final result = await repo.watchExpenses('g1', const ExpenseSearchFilter()).first;
    expect(result.items.map((e) => e.summary.title), ['Đã đồng bộ']);
  });

  test('watchHasPending: true khi nhóm còn mục chờ, false khi chỉ còn mục chết', () async {
    final id = await _enqueue(outbox, 'A');
    expect(await repo.watchHasPending('g1').first, isTrue);
    await outbox.markDead(id, status: 400, code: 'X', message: 'x');
    expect(await repo.watchHasPending('g1').first, isFalse);
  });

  test('danh sách tự phát lại khi hàng đợi đổi', () async {
    final values = <int>[];
    final sub = repo.watchExpenses('g1', const ExpenseSearchFilter()).listen((r) => values.add(r.items.length));
    await pumpEventQueue();
    await _enqueue(outbox, 'Mới');
    await pumpEventQueue();
    await sub.cancel();
    expect(values.first, 1);
    expect(values.last, 2);
  });

  test('computeGroupBalances bỏ qua dòng chết', () {
    final dead = CachedExpense.fromJson(expenseJson('x', 'X', paidBy: 'm1', amount: '10', shares: {'m2': '10'}),
        syncState: SyncState.dead);
    expect(computeGroupBalances([dead], const []).values.every((v) => v == '0'), isTrue);
  });
}
```

Thêm vào cuối `main()` của `group_sync_engine_test.dart`:

```dart
  test('verify lệch → xóa kho nhóm nhưng hàng đợi còn nguyên', () async {
    await store.putAll(Boxes.outbox, {
      'q1': {'localId': 'q1', 'groupId': 'g1'},
    });
    api.pages[0] = ChangesPage(
      expenses: [expenseJson('e1', 'A', paidBy: 'm1', amount: '100', shares: {'m1': '50', 'm2': '50'})],
      settlements: const [],
      revision: 1,
      hasMore: false,
    );
    groups.balances = {'m1': '70', 'm2': '-70'};
    await engine.refresh('g1', verify: true);
    expect(await store.get(Boxes.outbox, 'q1'), isNotNull);
  });
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/outbox_read_test.dart`
Expected: FAIL — `SyncState`, tham số `outbox:` chưa có.

- [ ] **Step 3: Model và hàm tính**

`sync_models.dart` — thay lớp `CachedExpense`:

```dart
/// Nguồn của một dòng khoản chi: kho bản sao, hay hàng đợi (spec G3-7, Mục 4.3).
enum SyncState { synced, pending, sending, dead }

/// Một khoản chi trong kho. Tái dùng `ExpenseSummary` cho giao diện; thêm mô tả để tìm kiếm.
class CachedExpense {
  const CachedExpense({required this.summary, required this.description, this.syncState = SyncState.synced});

  final ExpenseSummary summary;
  final String? description;
  final SyncState syncState;

  /// Mục bị máy chủ từ chối hiện trong danh sách nhưng không tính vào số liệu (spec quyết định 9).
  bool get counts => syncState != SyncState.dead;

  factory CachedExpense.fromJson(Map<String, dynamic> json, {SyncState syncState = SyncState.synced}) => CachedExpense(
        summary: ExpenseSummary.fromJson(json),
        description: json['description'] as String?,
        syncState: syncState,
      );
}
```

`group_finance.dart` — trong vòng lặp của `computeGroupBalances`, dòng đầu thân vòng `for (final e in expenses)`:

```dart
    if (!e.counts) continue;
```

và trong `summarizeGroup`:

```dart
  final live = expenses
      .where((e) => e.counts && (e.summary.status == 'ACTIVE' || e.summary.status == 'LOCKED'))
      .toList();
```

`expense_filter.dart` — `sumAmounts`:

```dart
String sumAmounts(Iterable<CachedExpense> items) => formatMoney(
      items.where((e) => e.counts).fold(BigInt.zero, (total, e) => total + parseMoney(e.summary.amount)),
    );
```

- [ ] **Step 4: Repository**

`repositories.dart` — thêm import `../queue/outbox_store.dart`; đổi `_watchStore` nhận thêm luồng thay đổi bên ngoài:

```dart
Stream<T> _watchStore<T>(LocalStore store, List<String> boxes, Future<T> Function() read, {Stream<void>? extra}) {
  // ... giữ nguyên thân, chỉ đổi dòng tạo `source`:
      source = (extra == null ? store.watch(boxes) : mergeChanges([store.watch(boxes), extra])).listen((_) => emit());
```

Thay lớp `GroupFinanceRepository`:

```dart
class GroupFinanceRepository {
  GroupFinanceRepository(this._store, {OutboxStore? outbox, Future<String?> Function()? currentUserId})
      : _outbox = outbox,
        _currentUserId = currentUserId ?? (() async => null);

  final LocalStore _store;
  final OutboxStore? _outbox;
  final Future<String?> Function() _currentUserId;

  /// Bản đã đồng bộ + mục hàng đợi của người đang đăng nhập (spec G3-7, Mục 4.3).
  Future<List<CachedExpense>> _readWithQueue(String groupId) async {
    final synced = await readCachedExpenses(_store, groupId);
    final outbox = _outbox;
    final owner = outbox == null ? null : await _currentUserId();
    if (outbox == null || owner == null) return synced;
    return [
      ...synced,
      for (final op in await outbox.pending(owner, groupId: groupId))
        CachedExpense.fromJson(
          op.preview,
          syncState: outbox.isSending(op.localId) ? SyncState.sending : SyncState.pending,
        ),
      for (final op in await outbox.dead(owner, groupId: groupId))
        CachedExpense.fromJson(op.preview, syncState: SyncState.dead),
    ];
  }

  Stream<FilteredExpenses> watchExpenses(String groupId, ExpenseSearchFilter filter) => _watchStore(
        _store,
        const [Boxes.expenses],
        () async {
          final items = applyExpenseFilter(await _readWithQueue(groupId), filter);
          return FilteredExpenses(
            items: items,
            totalAmount: sumAmounts(items),
            totalCount: items.where((e) => e.counts).length,
          );
        },
        extra: _outbox?.watch(),
      );

  Stream<GroupFinanceSummary> watchFinance(String groupId) => _watchStore(
        _store,
        const [Boxes.expenses, Boxes.settlements, Boxes.groups, Boxes.syncMeta],
        () async {
          final detailJson = await _store.get(Boxes.groups, Boxes.detailKey(groupId));
          final metaJson = await _store.get(Boxes.syncMeta, groupId);
          return summarizeGroup(
            await _readWithQueue(groupId),
            await readCachedSettlements(_store, groupId),
            members: detailJson == null ? const [] : GroupDetail.fromJson(detailJson).members,
            synced: metaJson != null && SyncMeta.fromJson(metaJson).lastSyncedAt != null,
          );
        },
        extra: _outbox?.watch(),
      );

  /// Nhóm còn thao tác chờ gửi — một điều kiện của nhãn "tạm tính".
  Stream<bool> watchHasPending(String groupId) {
    final outbox = _outbox;
    if (outbox == null) return Stream.value(false);
    return _watchStore(_store, const <String>[], () async {
      final owner = await _currentUserId();
      return owner != null && (await outbox.pending(owner, groupId: groupId)).isNotEmpty;
    }, extra: outbox.watch());
  }

  Stream<List<CachedSettlement>> watchSettlements(String groupId) =>
      _watchStore(_store, const [Boxes.settlements], () => readCachedSettlements(_store, groupId));
}
```

- [ ] **Step 5: Provider và nhãn tạm tính**

`offline_providers.dart` — thêm import `../../../features/profile/presentation/user_profile_notifier.dart` và `../queue/outbox_store.dart`; thêm (trên `groupFinanceRepositoryProvider`):

```dart
/// Id người đang đăng nhập; null khi chưa có phiên hoặc chưa đọc được hồ sơ.
Future<String?> readCurrentUserId(Ref ref) async {
  try {
    return (await ref.read(userProfileNotifierProvider.future)).id;
  } on Object {
    return null;
  }
}

/// Một thể hiện duy nhất: khóa tuần tự và tập "đang gửi" nằm trong nó.
final outboxStoreProvider = Provider<OutboxStore>((ref) => OutboxStore(ref.watch(localStoreProvider)));
```

đổi `groupFinanceRepositoryProvider`:

```dart
final groupFinanceRepositoryProvider = Provider<GroupFinanceRepository>(
  (ref) => GroupFinanceRepository(
    ref.watch(localStoreProvider),
    outbox: ref.watch(outboxStoreProvider),
    currentUserId: () => readCurrentUserId(ref),
  ),
);
```

và thêm sau `groupFinanceProvider`:

```dart
final hasPendingOutboxProvider = StreamProvider.autoDispose.family<bool, String>(
  (ref, groupId) => ref.watch(groupFinanceRepositoryProvider).watchHasPending(groupId),
);
```

`network_status.dart` — thay `isProvisionalProvider`:

```dart
/// Số liệu của nhóm là "tạm tính" khi đang ngoại tuyến, lượt đồng bộ gần nhất thất bại,
/// hoặc nhóm còn khoản chi chờ gửi (spec G3-7, Mục 4.3).
final isProvisionalProvider = Provider.autoDispose.family<bool, String>((ref, groupId) {
  final offline = ref.watch(networkStatusProvider) == NetworkStatus.offline;
  final failed = ref.watch(groupSyncMetaProvider(groupId)).value?.lastSyncFailed ?? false;
  final pending = ref.watch(hasPendingOutboxProvider(groupId)).value ?? false;
  return offline || failed || pending;
});
```

- [ ] **Step 6: Chạy toàn bộ test offline và các màn đọc kho**

Run: `cd mobile && flutter test test/core/offline test/features/groups test/features/balances && flutter analyze`
Expected: PASS (gồm 8 ca mới, ca `verify` mới, và mọi test G3-6 cũ — repository không truyền `outbox` vẫn chạy như trước).

- [ ] **Step 7: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/cache mobile/test/core/offline
git commit -m "feat(offline): merge outbox rows into expense lists and provisional totals"
```

---

### Task 5: `OutboxSender` — gửi theo thứ tự, phân loại lỗi, thử lại theo đợt

**Files:**
- Create: `mobile/lib/core/offline/sync/outbox_api.dart`
- Create: `mobile/lib/core/offline/sync/outbox_sender.dart`
- Modify: `mobile/lib/core/offline/cache/offline_providers.dart`
- Modify: `mobile/test/support/offline_fakes.dart`
- Test: `mobile/test/core/offline/outbox_sender_test.dart`

**Interfaces:**
- Consumes: `OutboxStore.beginSend/completeSend/abortSend/markDead` (Task 3); `Boxes.itemKey`, `Boxes.expenses`; `ApiException` (`statusCode`, `errorCode`, `message`, `isNetworkError`).
- Produces:
  - `OutboxApi({required Dio dio})` — `Future<Map<String, dynamic>> createExpense(String groupId, Map<String, dynamic> body, {required String idempotencyKey})`.
  - `const outboxRetryDelays = [30 giây, 1 phút, 2 phút, 5 phút]`.
  - `OutboxSender({required OutboxStore outbox, required LocalStore store, required OutboxApi api, required Future<String?> Function() currentUserId, bool Function()? serverReachable, void Function(String groupId)? onGroupSent, Timer Function(Duration, void Function())? startTimer})` — `Future<void> flush()`, `void cancelRetry()`.
  - Providers: `outboxApiProvider`, `outboxSenderProvider`.
  - Fakes test: `FakeOutboxApi`, `CountingOutboxSender`, `httpError(int status, {String code})`.

- [ ] **Step 1: Fakes dùng chung**

Trong `mobile/test/support/offline_fakes.dart`: thêm import `package:group_expense/core/offline/sync/outbox_api.dart`, `package:group_expense/core/offline/sync/outbox_sender.dart`; đổi `httpError`:

```dart
DioException httpError(int status, {String code = 'X'}) => DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.badResponse,
      error: ApiException(statusCode: status, errorCode: code, message: 'lỗi $status'),
    );
```

thêm cuối file:

```dart
/// Máy chủ giả có chống trùng: cùng khóa thì trả lại đúng bản đã tạo.
class FakeOutboxApi implements OutboxApi {
  final keys = <String>[];
  final created = <String, Map<String, dynamic>>{};

  /// Mỗi lần gọi lấy lỗi đầu danh sách (nếu có) thay vì trả kết quả.
  final errors = <Object>[];

  @override
  Future<Map<String, dynamic>> createExpense(String groupId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    return created.putIfAbsent(
      idempotencyKey,
      () => {
        ...expenseJson('srv-${created.length + 1}', body['title'] as String,
            amount: body['amount'] as String? ?? '10000'),
        'groupId': groupId,
        'version': 1,
      },
    );
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Bộ gửi giả cho widget test: chỉ đếm số lần được gọi.
class CountingOutboxSender implements OutboxSender {
  int flushes = 0;
  int cancels = 0;

  @override
  Future<void> flush() async => flushes++;

  @override
  void cancelRetry() => cancels++;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
```

- [ ] **Step 2: Viết test (đỏ)**

```dart
// mobile/test/core/offline/outbox_sender_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/sync/outbox_sender.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late FakeOutboxApi api;
  late List<String> refreshed;
  late List<Duration> timers;
  late List<void Function()> timerCallbacks;
  var reachable = true;
  String? owner = 'u1';
  var tick = 0;

  // Đồng hồ giả: trên Windows `DateTime.now` có thể trùng nhau giữa hai lần xếp hàng liền nhau.
  OutboxStore newOutbox() => OutboxStore(store, clock: () => DateTime.utc(2026, 10, 9).add(Duration(seconds: tick++)));

  OutboxSender newSender({OutboxStore? using}) => OutboxSender(
        outbox: using ?? outbox,
        store: store,
        api: api,
        currentUserId: () async => owner,
        serverReachable: () => reachable,
        onGroupSent: refreshed.add,
        startTimer: (d, cb) {
          timers.add(d);
          timerCallbacks.add(cb);
          return Timer(Duration.zero, () {}); // timer rỗng: không để lại timer treo sau test
        },
      );

  Future<String> enqueue(String title, {String groupId = 'g1', String who = 'u1'}) => outbox.enqueueCreate(
        groupId: groupId,
        ownerUserId: who,
        body: {'title': title, 'amount': '10000'},
        preview: {
          'title': title,
          'amount': '10000',
          'paidByMemberId': 'm1',
          'spentAt': '2026-10-09T05:00:00.000Z',
          'shares': <dynamic>[],
        },
      );

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = newOutbox();
    api = FakeOutboxApi();
    refreshed = [];
    timers = [];
    timerCallbacks = [];
    reachable = true;
    owner = 'u1';
  });

  test('gửi theo thứ tự tạo, header khóa = localId, ghi bản máy chủ vào kho, xóa khỏi hàng đợi', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    await newSender().flush();

    expect(api.keys, [a, b]);
    expect(await outbox.pending('u1'), isEmpty);
    final saved = await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'));
    expect(saved.map((e) => e['title']).toSet(), {'A', 'B'});
    expect(saved.first['revision'], 0);
    expect(refreshed, ['g1']);
  });

  test('mất mạng → dừng cả lượt, thao tác vẫn trong hàng đợi, không hẹn giờ', () async {
    await enqueue('A');
    await enqueue('B');
    api.errors.add(connectionError());
    await newSender().flush();

    expect(api.keys.length, 1);
    expect((await outbox.pending('u1')).length, 2);
    expect(timers, isEmpty);
    expect(refreshed, isEmpty);
  });

  test('5xx → giữ trong hàng đợi, hẹn thử lại 30s → 1m → 2m → 5m → 5m, thành công thì về lại 30s', () async {
    await enqueue('A');
    final sender = newSender();
    for (var i = 0; i < 5; i++) {
      api.errors.add(httpError(503));
      await sender.flush();
    }
    expect(timers, outboxRetryDelays + [const Duration(minutes: 5)]);
    expect((await outbox.pending('u1')).length, 1);

    await sender.flush(); // lần này thành công
    await enqueue('B');
    api.errors.add(httpError(500));
    await sender.flush();
    expect(timers.last, const Duration(seconds: 30));
  });

  test('hẹn giờ đến hạn thì tự gửi lại', () async {
    await enqueue('A');
    api.errors.add(httpError(502));
    await newSender().flush();
    timerCallbacks.single();
    await pumpEventQueue();
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('429 và 401 cũng là lỗi tạm thời', () async {
    await enqueue('A');
    final sender = newSender();
    api.errors.addAll([httpError(429), httpError(401)]);
    await sender.flush();
    await sender.flush();
    expect((await outbox.pending('u1')).length, 1);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('4xx nghiệp vụ → sang hàng đợi chết kèm mã lỗi, thao tác sau vẫn được gửi', () async {
    final a = await enqueue('A');
    await enqueue('B');
    api.errors.add(httpError(400, code: 'GROUP_ARCHIVED'));
    await newSender().flush();

    final dead = (await outbox.dead('u1')).single;
    expect(dead.localId, a);
    expect(dead.errorCode, 'GROUP_ARCHIVED');
    expect(dead.errorStatus, 400);
    expect(await outbox.pending('u1'), isEmpty);
    expect(api.created.length, 1);
  });

  test('hai lần flush đồng thời → mỗi thao tác gửi một lần', () async {
    await enqueue('A');
    await enqueue('B');
    final sender = newSender();
    await Future.wait([sender.flush(), sender.flush()]);
    expect(api.keys.length, 2);
  });

  test('xếp thêm thao tác trong lúc đang gửi → cùng lượt gửi luôn', () async {
    await enqueue('A');
    final sender = newSender();
    final first = sender.flush();
    await enqueue('B');
    await sender.flush();
    await first;
    expect(api.created.length, 2);
  });

  test('chỉ gửi thao tác của người đang đăng nhập', () async {
    await enqueue('Của u2', who: 'u2');
    await newSender().flush();
    expect(api.keys, isEmpty);
    owner = 'u2';
    await newSender().flush();
    expect(api.keys.length, 1);
  });

  test('chưa đăng nhập hoặc máy chủ không phản hồi → không gửi gì', () async {
    await enqueue('A');
    owner = null;
    await newSender().flush();
    owner = 'u1';
    reachable = false;
    await newSender().flush();
    expect(api.keys, isEmpty);
  });

  test('buộc đóng app giữa chừng (máy chủ đã ghi nhưng app mất phản hồi), mở lại → máy chủ chỉ có một bản mỗi khoản', () async {
    await enqueue('A');
    await enqueue('B');
    // Lần đầu: máy chủ ghi A nhưng app "chết" trước khi nhận phản hồi.
    final crashed = (await outbox.pending('u1')).first;
    await api.createExpense('g1', crashed.body, idempotencyKey: crashed.localId);

    // Mở lại app: kho cũ trên đĩa, OutboxStore và bộ gửi mới.
    outbox = newOutbox();
    await newSender(using: outbox).flush();

    expect(api.created.length, 2);
    expect(api.keys.where((k) => k == crashed.localId).length, 2);
    expect(await outbox.pending('u1'), isEmpty);
    expect((await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'))).length, 2);
  });

  test('classifySendError', () {
    expect(classifySendError(connectionError()).kind, SendFailure.offline);
    expect(classifySendError(httpError(500)).kind, SendFailure.retryLater);
    expect(classifySendError(httpError(403)).kind, SendFailure.rejected);
    expect(classifySendError(StateError('lạ')).kind, SendFailure.retryLater);
  });
}
```

- [ ] **Step 3: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/outbox_sender_test.dart`
Expected: FAIL — `outbox_sender.dart` không tồn tại.

- [ ] **Step 4: Cài đặt `OutboxApi` và `OutboxSender`**

```dart
// mobile/lib/core/offline/sync/outbox_api.dart
import 'package:dio/dio.dart';

/// Gọi máy chủ cho bộ gửi hàng đợi. Trả nguyên `data` để ghi đủ trường vào kho.
class OutboxApi {
  OutboxApi({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<Map<String, dynamic>> createExpense(String groupId, Map<String, dynamic> body,
      {required String idempotencyKey}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/expenses',
      data: body,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return response.data!['data'] as Map<String, dynamic>;
  }
}
```

```dart
// mobile/lib/core/offline/sync/outbox_sender.dart
import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../logging/app_logger.dart';
import '../../network/api_exception.dart';
import '../queue/outbox_store.dart';
import '../storage/local_store.dart';
import 'outbox_api.dart';

/// Chuỗi thời gian chờ khi máy chủ lỗi mà máy vẫn có mạng (spec Mục 5.2); giữ ở mức cuối.
const outboxRetryDelays = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
  Duration(minutes: 5),
];

enum SendFailure { offline, retryLater, rejected }

/// Lỗi tạm thời giữ thao tác trong hàng đợi; 4xx nghiệp vụ đưa sang hàng đợi chết.
/// Lỗi không rõ nguồn gốc coi là tạm thời — không bao giờ bỏ khoản chi vì một lỗi lạ.
({SendFailure kind, int status, String code, String message}) classifySendError(Object error) {
  final api = error is DioException && error.error is ApiException ? error.error! as ApiException : null;
  if (api == null) return (kind: SendFailure.retryLater, status: 0, code: 'UNKNOWN', message: '$error');
  final s = api.statusCode;
  final kind = api.isNetworkError
      ? SendFailure.offline
      : (s >= 500 || s == 429 || s == 401 || s < 400)
          ? SendFailure.retryLater
          : SendFailure.rejected;
  return (kind: kind, status: s, code: api.errorCode, message: api.message);
}

/// Response tạo khoản chi → dạng `ExpenseChange` của kho G3-6. `revision` 0: lượt kéo sau ghi đè theo id.
Map<String, dynamic> expenseChangeFromResponse(Map<String, dynamic> d) => {
      'id': d['id'],
      'title': d['title'],
      'description': d['description'],
      'amount': d['amount'],
      'paidByMemberId': d['paidByMemberId'],
      'createdByUserId': d['createdByUserId'],
      'spentAt': d['spentAt'],
      'status': d['status'],
      'shares': d['shares'],
      'revision': 0,
    };

/// Gửi hàng đợi lên máy chủ (spec G3-7, Mục 5). Không bao giờ ném lỗi ra ngoài.
class OutboxSender {
  OutboxSender({
    required OutboxStore outbox,
    required LocalStore store,
    required OutboxApi api,
    required Future<String?> Function() currentUserId,
    bool Function()? serverReachable,
    void Function(String groupId)? onGroupSent,
    Timer Function(Duration, void Function())? startTimer,
  })  : _outbox = outbox,
        _store = store,
        _api = api,
        _currentUserId = currentUserId,
        _serverReachable = serverReachable ?? (() => true),
        _onGroupSent = onGroupSent ?? ((_) {}),
        _startTimer = startTimer ?? Timer.new;

  final OutboxStore _outbox;
  final LocalStore _store;
  final OutboxApi _api;
  final Future<String?> Function() _currentUserId;
  final bool Function() _serverReachable;
  final void Function(String groupId) _onGroupSent;
  final Timer Function(Duration, void Function()) _startTimer;

  Future<void>? _running;
  bool _again = false;
  int _retryStep = 0;
  Timer? _retryTimer;

  /// Một lượt một lúc. Gọi khi đang chạy thì nhận lại lượt đó, và lượt đó chạy thêm một vòng
  /// để không sót thao tác vừa xếp hàng.
  Future<void> flush() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() {
      _running = null;
    });
  }

  /// Dừng hẹn giờ thử lại khi app xuống nền; lần quay lại foreground sẽ gửi lại.
  void cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _flushOnce();
    } while (_again);
  }

  Future<void> _flushOnce() async {
    if (!_serverReachable()) return;
    final owner = await _currentUserId();
    if (owner == null) return;
    final sentGroups = <String>{};
    try {
      for (;;) {
        final op = await _outbox.beginSend(owner);
        if (op == null) return;
        try {
          final data = await _api.createExpense(op.groupId, op.body, idempotencyKey: op.localId);
          await _store.putAll(Boxes.expenses, {
            Boxes.itemKey(op.groupId, data['id'] as String): expenseChangeFromResponse(data),
          });
          await _outbox.completeSend(op.localId);
          sentGroups.add(op.groupId);
          _retryStep = 0;
          cancelRetry();
        } on Object catch (e) {
          final failure = classifySendError(e);
          switch (failure.kind) {
            case SendFailure.rejected:
              AppLogger.warning('Máy chủ từ chối thao tác ${op.localId}: ${failure.code}', context: 'Outbox');
              await _outbox.markDead(op.localId, status: failure.status, code: failure.code, message: failure.message);
            case SendFailure.offline:
              await _outbox.abortSend(op.localId);
              return;
            case SendFailure.retryLater:
              AppLogger.warning('Gửi thao tác ${op.localId} lỗi tạm thời: ${failure.code}', context: 'Outbox');
              await _outbox.abortSend(op.localId);
              _scheduleRetry();
              return;
          }
        }
      }
    } finally {
      sentGroups.forEach(_onGroupSent);
    }
  }

  void _scheduleRetry() {
    cancelRetry();
    final delay = outboxRetryDelays[min(_retryStep, outboxRetryDelays.length - 1)];
    _retryStep++;
    _retryTimer = _startTimer(delay, () {
      _retryTimer = null;
      flush();
    });
  }
}
```

- [ ] **Step 5: Provider**

`offline_providers.dart` — thêm import `../sync/outbox_api.dart`, `../sync/outbox_sender.dart`; thêm cuối khối provider hàng đợi:

```dart
final outboxApiProvider = Provider<OutboxApi>((ref) => OutboxApi(dio: ref.watch(dioProvider)));

final outboxSenderProvider = Provider<OutboxSender>((ref) {
  final sender = OutboxSender(
    outbox: ref.watch(outboxStoreProvider),
    store: ref.watch(localStoreProvider),
    api: ref.watch(outboxApiProvider),
    currentUserId: () => readCurrentUserId(ref),
    serverReachable: () =>
        ref.read(deviceOnlineProvider) && ref.read(networkStatusProvider) != NetworkStatus.offline,
    // Kéo `revision` mới và mọi thay đổi khác của nhóm vừa nhận khoản chi.
    onGroupSent: (groupId) => ref.read(groupSyncEngineProvider).refresh(groupId),
  );
  ref.onDispose(sender.cancelRetry);
  return sender;
});
```

- [ ] **Step 6: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/core/offline && flutter analyze`
Expected: PASS 12 ca mới và mọi test offline cũ.

- [ ] **Step 7: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline mobile/test/support/offline_fakes.dart mobile/test/core/offline/outbox_sender_test.dart
git commit -m "feat(offline): send outbox in order with idempotency keys and dead-letter routing"
```

---

### Task 6: Kích hoạt gửi — có mạng lại, quay lại foreground, đăng nhập

**Files:**
- Modify: `mobile/lib/core/offline/widgets/offline_shell.dart:45-58`
- Modify: `mobile/lib/features/auth/presentation/login_screen.dart:39-45`
- Test: `mobile/test/core/offline/offline_shell_test.dart`

**Interfaces:**
- Consumes: `outboxSenderProvider` (`flush`, `cancelRetry`), `CountingOutboxSender`, `FakeOutboxApi` (Task 5).

- [ ] **Step 1: Viết test (đỏ)**

Trong `offline_shell_test.dart`:
- Thêm import `package:group_expense/core/offline/queue/outbox_store.dart`, `package:group_expense/features/profile/domain/user_profile.dart`, `package:group_expense/features/profile/presentation/user_profile_notifier.dart`, `../../support/offline_fakes.dart`.
- Ghi thứ tự gọi: đổi `_CountingEngine` thành nhận một list chung:

```dart
class _CountingEngine implements GroupSyncEngine {
  _CountingEngine(this.log);

  final List<String> log;
  int get syncAllCalls => log.where((e) => e == 'sync').length;

  @override
  Future<void> syncMyGroups({bool force = false}) async => log.add('sync');

  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LoggingSender extends CountingOutboxSender {
  _LoggingSender(this.log);

  final List<String> log;

  @override
  Future<void> flush() async {
    await super.flush();
    log.add('flush');
  }
}
```

- Trong `pump`: tạo `log = <String>[]`, `engine = _CountingEngine(log)`, `sender = _LoggingSender(log)` và thêm override `outboxSenderProvider.overrideWithValue(sender)` (khai báo `late List<String> log; late _LoggingSender sender;` cạnh `engine`).
- Thêm test:

```dart
  testWidgets('có kết nối lại → gửi hàng đợi TRƯỚC rồi mới kéo dữ liệu', (tester) async {
    await pump(tester);
    connectivity.add(true);
    await tester.pumpAndSettle();
    expect(log, ['flush', 'sync']);
  });

  testWidgets('app xuống nền → dừng hẹn giờ thử lại; quay lại → gửi tiếp', (tester) async {
    await pump(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(sender.cancels, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(log, ['flush', 'sync']);
  });
```

- Thêm một test đầu-cuối với bộ gửi thật (ca bắt buộc "có mạng trở lại → tự gửi lên"):

```dart
class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

  testWidgets('tạo khoản chi lúc mất mạng, có mạng trở lại → tự gửi lên không cần bấm gì', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final api = FakeOutboxApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          outboxStoreProvider.overrideWithValue(outbox),
          outboxApiProvider.overrideWithValue(api),
          connectivityChangesProvider.overrideWithValue(const Stream<bool>.empty()),
          groupSyncEngineProvider.overrideWithValue(_CountingEngine(<String>[])),
          authServiceProvider.overrideWithValue(_SignedInAuth()),
          userProfileNotifierProvider.overrideWith(_Me.new),
        ],
        child: const MaterialApp(home: OfflineShell(child: Text('nội dung'))),
      ),
    );
    final c = ProviderScope.containerOf(tester.element(find.text('nội dung')));
    // Máy chủ không với tới được (mất mạng thật, hoặc Wi-Fi có nhưng chưa ra được internet).
    c.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();
    await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {'title': 'Ăn trưa', 'amount': '10000'},
      preview: {'title': 'Ăn trưa', 'amount': '10000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await c.read(outboxSenderProvider).flush(); // đang ngoại tuyến: không gửi
    expect(api.keys, isEmpty);

    // Có mạng trở lại: trong app thật do heartbeat / request thành công chuyển trạng thái.
    c.read(networkStatusProvider.notifier).set(NetworkStatus.online);
    await tester.pumpAndSettle();

    expect(api.keys.length, 1);
    expect(await outbox.pending('u1'), isEmpty);
  });
```

Nếu test cũ `'có kết nối lại → tự đồng bộ mọi nhóm'` đỏ vì `_syncAll` nay có thêm một `await`, đổi `await tester.pump();` của nó thành `await tester.pumpAndSettle();` — hành vi không đổi.

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/offline_shell_test.dart`
Expected: FAIL — `log` chỉ có `['sync']`; `cancels` = 0; ca đầu-cuối không gọi API.

- [ ] **Step 3: Cài đặt**

`offline_shell.dart`:

```dart
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncAll();
    // Spec G3-7 Mục 5.2: hẹn giờ thử lại chỉ chạy khi app ở foreground.
    if (state == AppLifecycleState.paused) ref.read(outboxSenderProvider).cancelRetry();
  }

  // Shell bọc cả màn đăng nhập: chưa có phiên thì không gọi API nào (tránh 401 khi khởi động).
  // Gửi hàng đợi TRƯỚC khi kéo: lượt kéo nhận luôn các khoản chi vừa gửi.
  Future<void> _syncAll() async {
    if (ref.read(networkStatusProvider) == NetworkStatus.offline) return;
    if (await ref.read(authServiceProvider).checkSession() != AuthStatus.authenticated) return;
    await ref.read(outboxSenderProvider).flush();
    ref.read(groupSyncEngineProvider).syncMyGroups();
  }
```

(xóa hai dòng comment `ponytail:` cũ phía trên `_syncAll` nếu chúng không còn đúng — giữ nguyên nếu vẫn đúng.)

`login_screen.dart` — cuối `_resetProfileForNewSession`, thêm import `dart:async` và:

```dart
    ref.invalidate(userProfileNotifierProvider);
    // Gửi tiếp khoản chi chưa đồng bộ của chính tài khoản này (spec G3-7, quyết định 6).
    unawaited(ref.read(outboxSenderProvider).flush());
```

Kiểm tra `login_screen_test.dart`: nếu test dựng `ProviderScope` mà không override `outboxSenderProvider`, thêm `outboxSenderProvider.overrideWithValue(CountingOutboxSender())` vào overrides của nó (import `../../support/offline_fakes.dart`).

- [ ] **Step 4: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/core/offline test/features/auth && flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/widgets/offline_shell.dart mobile/lib/features/auth/presentation/login_screen.dart mobile/test/core/offline/offline_shell_test.dart mobile/test/features/auth
git commit -m "feat(offline): flush outbox on reconnect, resume and sign-in"
```

---

### Task 7: Màn tạo khoản chi — xếp hàng trước, sửa mục chờ / chết, ngoại tuyến

**Files:**
- Modify: `mobile/lib/features/expenses/presentation/create_expense_screen.dart`
- Modify: `mobile/lib/core/router/app_router.dart:129-135`
- Test: `mobile/test/features/expenses/create_expense_screen_test.dart` (mới)

**Interfaces:**
- Consumes: `outboxStoreProvider` (`enqueueCreate`, `updatePending`, `revive`, `find`), `outboxSenderProvider.flush`, `OutboxEditRejected`, `deviceOnlineProvider`, `networkStatusProvider`, `CountingOutboxSender`.
- Produces: `CreateExpenseScreen({String? groupId, String? expenseId, String? pendingLocalId, String? deadLocalId})`; route `AppRoute.createExpense` nhận query `pendingLocalId`, `deadLocalId`.

- [ ] **Step 1: Viết test (đỏ)**

```dart
// mobile/test/features/expenses/create_expense_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/group_sync_engine.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/features/expenses/presentation/create_expense_screen.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

class _Me extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'An', email: 'an@x');
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _NoopEngine implements GroupSyncEngine {
  @override
  Future<void> refresh(String groupId, {bool verify = false, bool force = false}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _members = [
  GroupMember(id: 'm1', userId: 'u1', displayName: 'An', avatarUrl: null, role: 'OWNER', joinedAt: DateTime.utc(2026)),
  GroupMember(id: 'm2', userId: 'u2', displayName: 'Bình', avatarUrl: null, role: 'MEMBER', joinedAt: DateTime.utc(2026)),
];

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late CountingOutboxSender sender;

  setUp(() async {
    store = InMemoryLocalStore();
    outbox = OutboxStore(store);
    sender = CountingOutboxSender();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail(members: _members).toJson()});
  });

  Future<void> pump(WidgetTester tester, {bool offline = true, String? pendingLocalId, String? deadLocalId}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          outboxStoreProvider.overrideWithValue(outbox),
          outboxSenderProvider.overrideWithValue(sender),
          groupSyncEngineProvider.overrideWithValue(_NoopEngine()),
          userProfileNotifierProvider.overrideWith(_Me.new),
          networkStatusProvider.overrideWith(offline ? _Offline.new : _Online.new),
          deviceOnlineProvider.overrideWith(offline ? _DeviceOffline.new : _DeviceOnline.new),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) =>
                      CreateExpenseScreen(groupId: 'g1', pendingLocalId: pendingLocalId, deadLocalId: deadLocalId),
                )),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSave(WidgetTester tester, {String title = 'Ăn trưa', String amount = '100000'}) async {
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byType(TextField).at(2), amount);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();
  }

  testWidgets('ngoại tuyến: lưu → vào hàng đợi kèm phần chia, gọi gửi, đóng màn, báo sẽ đồng bộ', (tester) async {
    await pump(tester);
    await fillAndSave(tester);

    final op = (await outbox.pending('u1')).single;
    expect(op.groupId, 'g1');
    expect(op.body['title'], 'Ăn trưa');
    expect(op.body['split'], {'kind': 'EQUAL', 'participants': ['m1', 'm2']});
    expect((op.preview['shares'] as List).length, 2);
    expect(sender.flushes, 1);
    expect(find.text('mở'), findsOneWidget);
    expect(find.text('Đã lưu, sẽ đồng bộ khi có mạng'), findsOneWidget);
  });

  testWidgets('có mạng: cũng xếp hàng trước rồi đóng ngay', (tester) async {
    await pump(tester, offline: false);
    await fillAndSave(tester);
    expect((await outbox.pending('u1')).length, 1);
    expect(find.text('Đã thêm khoản chi'), findsOneWidget);
  });

  testWidgets('ngoại tuyến: nút chọn ảnh vô hiệu kèm giải thích', (tester) async {
    await pump(tester);
    final button = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Chọn ảnh'));
    expect(button.onPressed, isNull);
    expect(find.text('Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ'), findsOneWidget);
  });

  testWidgets('ngoại tuyến, nhóm chưa từng tải về máy → báo cần mạng thay vì quay mãi', (tester) async {
    await store.deleteAll(Boxes.groups, [Boxes.detailKey('g1')]);
    await pump(tester);
    expect(find.text('Cần kết nối mạng một lần để tải nhóm này'), findsOneWidget);
  });

  testWidgets('sửa khoản chi đang chờ: điền sẵn, lưu đè đúng mục, giữ khóa', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Cũ',
        'amount': '50000',
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Cũ', 'amount': '50000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await pump(tester, pendingLocalId: id);
    expect(find.text('Cũ'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Mới');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    final op = (await outbox.pending('u1')).single;
    expect(op.localId, id);
    expect(op.body['title'], 'Mới');
  });

  testWidgets('sửa đúng lúc khoản chi đang được gửi → từ chối, giữ màn và dữ liệu đã nhập', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Cũ',
        'amount': '50000',
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Cũ', 'amount': '50000', 'paidByMemberId': 'm1', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await pump(tester, pendingLocalId: id);
    await outbox.beginSend('u1');

    await tester.enterText(find.byType(TextField).at(0), 'Mới');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(find.text('Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa.'), findsOneWidget);
    expect(find.text('Mới'), findsOneWidget);
    expect((await outbox.find(id))!.body['title'], 'Cũ');
  });

  testWidgets('sửa và gửi lại mục chết → về hàng chờ với dữ liệu mới, cùng khóa', (tester) async {
    final id = await outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': 'Bị từ chối',
        'amount': '50000',
        'paidByMemberId': 'm2',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {'title': 'Bị từ chối', 'amount': '50000', 'paidByMemberId': 'm2', 'spentAt': '2026-10-09T05:00:00.000Z', 'shares': <dynamic>[]},
    );
    await outbox.beginSend('u1');
    await outbox.markDead(id, status: 400, code: 'INVALID_PAID_BY', message: 'x');

    await pump(tester, deadLocalId: id);
    await tester.enterText(find.byType(TextField).at(0), 'Đã sửa');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lưu khoản chi'));
    await tester.tap(find.text('Lưu khoản chi'));
    await tester.pumpAndSettle();

    expect(await outbox.dead('u1'), isEmpty);
    final op = (await outbox.pending('u1')).single;
    expect(op.localId, id);
    expect(op.body['title'], 'Đã sửa');
    expect(sender.flushes, 1);
  });
}
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/features/expenses/create_expense_screen_test.dart`
Expected: FAIL — tham số `pendingLocalId` / `deadLocalId` chưa có.

- [ ] **Step 3: Router**

`app_router.dart`:

```dart
        builder: (context, state) => CreateExpenseScreen(
          groupId: state.uri.queryParameters['groupId'],
          expenseId: state.uri.queryParameters['expenseId'],
          pendingLocalId: state.uri.queryParameters['pendingLocalId'],
          deadLocalId: state.uri.queryParameters['deadLocalId'],
        ),
```

- [ ] **Step 4: Màn hình**

Trong `create_expense_screen.dart`:

(a) Import thêm:

```dart
import 'dart:async';

import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/widgets/empty_state_view.dart';
```

(b) Provider chi tiết nhóm phát cả `null` (để màn biết kho chưa có nhóm), thêm provider đọc mục hàng đợi:

```dart
final _groupDetailForExpenseProvider = StreamProvider.autoDispose.family<GroupDetail?, String>((ref, groupId) {
  ref.read(groupSyncEngineProvider).refresh(groupId);
  return ref.watch(groupsRepositoryProvider).watchGroupDetail(groupId);
});

final _queuedOpProvider = FutureProvider.autoDispose.family<OutboxOp?, String>(
  (ref, localId) => ref.watch(outboxStoreProvider).find(localId),
);
```

(c) Widget nhận hai tham số mới:

```dart
  const CreateExpenseScreen({this.groupId, this.expenseId, this.pendingLocalId, this.deadLocalId, super.key});

  // ... giữ hai field cũ

  /// Sửa một khoản chi đang chờ trong hàng đợi (chưa đồng bộ).
  final String? pendingLocalId;

  /// Sửa và gửi lại một khoản chi trong hàng đợi chết.
  final String? deadLocalId;
```

(d) Trong state: thêm getter và cờ:

```dart
  String? get _queuedLocalId => widget.pendingLocalId ?? widget.deadLocalId;

  bool get _offline =>
      !ref.read(deviceOnlineProvider) || ref.read(networkStatusProvider) == NetworkStatus.offline;
```

(e) `build`: tiêu đề và nhánh nạp dữ liệu (thay khối `lockedToGroup ? AsyncValueView(...)` bằng):

```dart
      appBar: AppBar(
        title: Text(_isEditing || _queuedLocalId != null ? 'Sửa khoản chi' : 'Thêm khoản chi'),
      ),
      body: lockedToGroup
          ? AsyncValueView(
              value: ref.watch(_groupDetailForExpenseProvider(widget.groupId!)),
              onRetry: () => ref.invalidate(_groupDetailForExpenseProvider(widget.groupId!)),
              loading: (context) => _formSkeleton(),
              data: (group) {
                if (group == null) return _groupMissing();
                if (_isEditing) {
                  return AsyncValueView(
                    value: ref.watch(_expenseDetailProvider(widget.expenseId!)),
                    onRetry: () => ref.invalidate(_expenseDetailProvider(widget.expenseId!)),
                    loading: (context) => _formSkeleton(),
                    data: (detail) => _buildForm(context, group: group, detail: detail),
                  );
                }
                final queuedId = _queuedLocalId;
                if (queuedId == null) return _buildForm(context, group: group, detail: null);
                return AsyncValueView(
                  value: ref.watch(_queuedOpProvider(queuedId)),
                  loading: (context) => _formSkeleton(),
                  data: (op) {
                    if (op == null) {
                      return const EmptyStateView(message: 'Khoản chi này đã được gửi lên máy chủ hoặc đã bị xóa');
                    }
                    if (!_prefilled) {
                      _prefillFromBody(op.body);
                      _prefilled = true;
                    }
                    return _buildForm(context, group: group, detail: null);
                  },
                );
              },
            )
```

Nhánh chọn nhóm (`_buildGroupPickerThenForm`) — `data:` đổi thành:

```dart
                data: (group) => group == null ? _groupMissing() : _buildForm(context, group: group, detail: null),
```

(f) Thêm hai hàm:

```dart
  /// Kho chưa có nhóm: có mạng thì chờ lượt đồng bộ đầu; ngoại tuyến thì nói rõ cần mạng.
  Widget _groupMissing() => ref.watch(deviceOnlineProvider)
      ? _formSkeleton()
      : const EmptyStateView(message: 'Cần kết nối mạng một lần để tải nhóm này', icon: Icons.cloud_off_rounded);

  /// Điền form từ request body đã xếp hàng — giữ được cả % và số suất gốc (khác `_prefillFromDetail`).
  void _prefillFromBody(Map<String, dynamic> body) {
    _titleController.text = body['title'] as String;
    _descriptionController.text = body['description'] as String? ?? '';
    _amountController.text = body['amount'] as String;
    _selectedPayerMemberId = body['paidByMemberId'] as String;
    _spentAt = DateTime.parse(body['spentAt'] as String).toLocal();
    _existingReceiptUrl = body['receiptUrl'] as String?;
    final split = body['split'] as Map<String, dynamic>;
    switch (split['kind']) {
      case 'EXACT':
        _splitMethod = SplitMethod.exact;
        (split['amounts'] as Map<String, dynamic>)
            .forEach((id, v) => _controllerFor(_exactControllers, id).text = v as String);
      case 'PERCENTAGE':
        _splitMethod = SplitMethod.percentage;
        (split['percents'] as Map<String, dynamic>).forEach((id, v) {
          final p = v as num;
          _controllerFor(_percentControllers, id).text = p == p.roundToDouble() ? '${p.toInt()}' : '$p';
        });
      case 'SHARE':
        _splitMethod = SplitMethod.share;
        (split['shares'] as Map<String, dynamic>)
            .forEach((id, v) => _controllerFor(_shareControllers, id).text = v as String);
      default:
        _splitMethod = SplitMethod.equal;
        _equalParticipants.addAll((split['participants'] as List<dynamic>).cast<String>());
    }
  }
```

(g) Phần ảnh hóa đơn trong `_buildForm` — thay nhánh `else OutlinedButton.icon(...)` cuối cùng:

```dart
          else ...[
            OutlinedButton.icon(
              onPressed: offline ? null : _pickReceiptImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Chọn ảnh'),
            ),
            if (offline)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
          ],
```

với `final offline = !ref.watch(deviceOnlineProvider) || ref.watch(networkStatusProvider) == NetworkStatus.offline;` khai báo đầu `_buildForm` (dùng `watch` để form cập nhật khi mạng đổi).

(h) `_submit` — giữ nguyên phần kiểm tra đầu hàm (từ đầu tới `setState(() => _isSubmitting = true);`). Thay toàn bộ khối `try { … } on Object catch … finally { … }` bằng:

```dart
    try {
      String? receiptUrl;
      if (_pickedReceipt != null) {
        receiptUrl = await _uploadReceipt(_pickedReceipt!);
      }

      if (!_isEditing) {
        await _saveToOutbox(group, receiptUrl ?? _existingReceiptUrl);
        return;
      }

      // Sửa khoản chi ĐÃ đồng bộ: vẫn gọi thẳng API, bắt buộc có mạng (spec G3-7, quyết định 2).
      final result = await ref.read(expensesServiceProvider).updateExpense(widget.expenseId!, {
        'title': _titleController.text.trim(),
        if (_descriptionController.text.trim().isNotEmpty) 'description': _descriptionController.text.trim(),
        if (receiptUrl != null) 'receiptUrl': receiptUrl,
        'version': _version,
        // LOCKED (QT-16): không được gửi các key này dù giá trị không đổi —
        // backend chặn thẳng nếu thấy có mặt, xem Mục 7.4.
        if (!isLocked) ...{
          'amount': _amountController.text,
          'paidByMemberId': _selectedPayerMemberId,
          'spentAt': _spentAt.toUtc().toIso8601String(),
          'split': buildSplitPayload(
            method: _splitMethod,
            participants: _equalParticipants.toList(),
            amounts: _exactControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
            percents: _percentControllers.map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
            shares: _shareControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
          ),
        },
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu thay đổi')));
        Navigator.of(context).pop(ExpenseChangeResult(summary: result, wasEdit: true));
      }
    } on OutboxEditRejected catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppFailure.fromDio(e).message ?? (_isEditing ? 'Không lưu được thay đổi' : 'Không tạo được khoản chi'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
```

Thêm hàm:

```dart
  /// Một đường ghi (spec G3-7, quyết định 3): lưu vào hàng đợi trên đĩa trước, gửi ngầm, đóng màn ngay.
  Future<void> _saveToOutbox(GroupDetail group, String? receiptUrl) async {
    final myUserId = ref.read(userProfileNotifierProvider).value?.id;
    if (myUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chưa tải được hồ sơ, thử lại sau')));
      return;
    }
    final shares = _currentPreview().shares!;
    final spentAt = _spentAt.toUtc().toIso8601String();
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final body = <String, dynamic>{
      'title': title,
      if (description.isNotEmpty) 'description': description,
      'amount': _amountController.text,
      'paidByMemberId': _selectedPayerMemberId,
      'spentAt': spentAt,
      if (receiptUrl != null) 'receiptUrl': receiptUrl,
      'split': buildSplitPayload(
        method: _splitMethod,
        participants: _equalParticipants.toList(),
        amounts: _exactControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
        percents: _percentControllers.map((k, c) => MapEntry(k, double.tryParse(c.text) ?? 0)),
        shares: _shareControllers.map((k, c) => MapEntry(k, c.text.isEmpty ? '0' : c.text)),
      ),
    };
    final preview = <String, dynamic>{
      'title': title,
      'description': description.isEmpty ? null : description,
      'amount': _amountController.text,
      'paidByMemberId': _selectedPayerMemberId,
      'spentAt': spentAt,
      'shares': [
        for (final e in shares.entries) {'groupMemberId': e.key, 'amount': e.value},
      ],
    };

    final outbox = ref.read(outboxStoreProvider);
    if (widget.pendingLocalId != null) {
      await outbox.updatePending(widget.pendingLocalId!, body: body, preview: preview);
    } else if (widget.deadLocalId != null) {
      await outbox.revive(widget.deadLocalId!, body: body, preview: preview);
    } else {
      await outbox.enqueueCreate(groupId: group.id, ownerUserId: myUserId, body: body, preview: preview);
    }
    unawaited(ref.read(outboxSenderProvider).flush());

    if (!mounted) return;
    final message = _offline
        ? 'Đã lưu, sẽ đồng bộ khi có mạng'
        : _queuedLocalId != null
            ? 'Đã lưu thay đổi'
            : 'Đã thêm khoản chi';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }
```

Lưu ý: ảnh chỉ chọn được khi có mạng, nên `_uploadReceipt` trong `_submit` chỉ chạy lúc có mạng; khoản chi tạo ngoại tuyến không có ảnh (spec quyết định 5).

- [ ] **Step 5: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/features/expenses && flutter analyze`
Expected: PASS 7 ca mới.

- [ ] **Step 6: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/features/expenses/presentation/create_expense_screen.dart mobile/lib/core/router/app_router.dart mobile/test/features/expenses/create_expense_screen_test.dart
git commit -m "feat(expenses): save new expenses to the outbox first; edit queued expenses offline"
```

---

### Task 8: Tab Khoản chi — dòng chờ / chết, đề xuất xử lý, khóa sửa khi ngoại tuyến

**Files:**
- Create: `mobile/lib/core/offline/sync/dead_letter_advice.dart`
- Create: `mobile/lib/features/groups/presentation/queued_expense_sheet.dart`
- Modify: `mobile/lib/features/groups/presentation/group_detail_screen.dart:789-944`
- Test: `mobile/test/core/offline/dead_letter_advice_test.dart` (mới), `mobile/test/features/groups/group_detail_screen_test.dart`

**Interfaces:**
- Consumes: `CachedExpense.syncState` (Task 4), `OutboxStore.find/remove/revive`, `OutboxEditRejected` (Task 3), `outboxSenderProvider.flush` (Task 5), route `pendingLocalId` / `deadLocalId` (Task 7).
- Produces:
  - `enum DeadLetterAction { resend, editAndResend, discard }` với `label`: `'Gửi lại'`, `'Sửa và gửi lại'`, `'Bỏ'`.
  - `class DeadLetterAdvice { String message; String? hint; List<DeadLetterAction> actions; }`
  - `DeadLetterAdvice adviceFor({int? status, String? code, String? serverMessage})`
  - `Future<void> showQueuedExpenseSheet(BuildContext context, {required GroupDetail group, required CachedExpense expense})`

- [ ] **Step 1: Test bảng đề xuất (đỏ)**

```dart
// mobile/test/core/offline/dead_letter_advice_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/sync/dead_letter_advice.dart';

void main() {
  test('403 và 404 chỉ còn Bỏ', () {
    expect(adviceFor(status: 403, code: 'FORBIDDEN').actions, [DeadLetterAction.discard]);
    expect(adviceFor(status: 403, code: 'FORBIDDEN').message, 'Bạn không còn là thành viên nhóm này');
    expect(adviceFor(status: 404, code: 'NOT_FOUND').message, 'Nhóm không còn tồn tại');
  });

  test('GROUP_ARCHIVED → Gửi lại hoặc Bỏ', () {
    final a = adviceFor(status: 400, code: 'GROUP_ARCHIVED');
    expect(a.message, 'Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến');
    expect(a.actions, [DeadLetterAction.resend, DeadLetterAction.discard]);
  });

  test('người trả / phần chia không hợp lệ → Sửa và gửi lại', () {
    expect(adviceFor(status: 400, code: 'INVALID_PAID_BY').message, 'Người trả tiền đã rời nhóm');
    expect(adviceFor(status: 400, code: 'INVALID_SPLIT').actions.first, DeadLetterAction.editAndResend);
  });

  test('400 khác → nêu thông điệp máy chủ, Sửa và gửi lại', () {
    final a = adviceFor(status: 400, code: 'INVALID_AMOUNT', serverMessage: 'Số tiền khoản chi phải lớn hơn 0');
    expect(a.message, 'Dữ liệu không hợp lệ: Số tiền khoản chi phải lớn hơn 0');
    expect(a.actions, [DeadLetterAction.editAndResend, DeadLetterAction.discard]);
  });

  test('mã lạ → đủ ba hành động', () {
    final a = adviceFor(status: 409, code: 'IDEMPOTENCY_KEY_REUSED', serverMessage: 'Khóa đã dùng');
    expect(a.message, 'Khóa đã dùng');
    expect(a.actions, DeadLetterAction.values);
  });
}
```

- [ ] **Step 2: Test màn hình (đỏ)**

Trong `group_detail_screen_test.dart`:
- Thêm import `package:group_expense/core/offline/queue/outbox_store.dart`.
- `_pumpScreen` nhận thêm `OutboxStore? outbox, CountingOutboxSender? sender` và thêm hai override (luôn có, để số override không đổi giữa các lần pump):

```dart
        outboxStoreProvider.overrideWithValue(outbox ?? OutboxStore(store ?? InMemoryLocalStore())),
        outboxSenderProvider.overrideWithValue(sender ?? CountingOutboxSender()),
```

  (khi truyền `store` mà không truyền `outbox`, tạo `OutboxStore(store)` trên cùng kho — đặt `final s = store ?? InMemoryLocalStore();` đầu hàm và dùng `s` cho cả `localStoreProvider` lẫn `OutboxStore(s)`.)
- Hàm tiện:

```dart
Future<String> _enqueue(OutboxStore outbox, String title, {String amount = '20000'}) => outbox.enqueueCreate(
      groupId: 'g1',
      ownerUserId: 'u1',
      body: {
        'title': title,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'split': {'kind': 'EQUAL', 'participants': ['m1', 'm2']},
      },
      preview: {
        'title': title,
        'description': null,
        'amount': amount,
        'paidByMemberId': 'm1',
        'spentAt': '2026-10-09T05:00:00.000Z',
        'shares': [
          {'groupMemberId': 'm1', 'amount': amount},
        ],
      },
    );
```

- Các test:

```dart
  testWidgets('dòng chờ hiện "Chờ đồng bộ" và được cộng vào tổng; dòng chết hiện đỏ, không cộng', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await _enqueue(outbox, 'Chờ gửi', amount: '20000');
    final dead = await _enqueue(outbox, 'Bị từ chối', amount: '70000');
    await outbox.markDead(dead, status: 400, code: 'GROUP_ARCHIVED', message: 'x');

    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    expect(find.text('Chờ đồng bộ'), findsOneWidget);
    expect(find.text('Chưa lưu được lên máy chủ'), findsOneWidget);
    expect(find.text('Tổng cộng (1)'), findsOneWidget);
    expect(find.text('20k'), findsWidgets);
  });

  testWidgets('chạm dòng chờ → sheet Sửa / Xóa; Xóa có xác nhận rồi bỏ khỏi hàng đợi', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    await _enqueue(outbox, 'Chờ gửi');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    await tester.tap(find.text('Chờ gửi'));
    await tester.pumpAndSettle();
    expect(find.text('Khoản chi đang chờ gửi lên máy chủ'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);

    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();

    expect(await outbox.pending('u1'), isEmpty);
    expect(find.text('Chờ gửi'), findsNothing);
  });

  testWidgets('chạm dòng chết → hiện đề xuất theo mã lỗi; Gửi lại đưa về hàng chờ và gọi gửi', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final sender = CountingOutboxSender();
    final id = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(id, status: 400, code: 'GROUP_ARCHIVED', message: 'Nhóm đã lưu trữ');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox, sender: sender);

    await tester.tap(find.text('Bị từ chối'));
    await tester.pumpAndSettle();
    expect(find.text('Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến'), findsOneWidget);

    await tester.tap(find.text('Gửi lại'));
    await tester.pumpAndSettle();
    expect((await outbox.pending('u1')).single.localId, id);
    expect(sender.flushes, 1);
  });

  testWidgets('Bỏ một dòng chết phải xác nhận', (tester) async {
    final store = InMemoryLocalStore();
    final outbox = OutboxStore(store);
    final id = await _enqueue(outbox, 'Bị từ chối');
    await outbox.markDead(id, status: 403, code: 'FORBIDDEN', message: 'x');
    await _pumpScreen(tester, detail: groupDetail(members: _members), store: store, outbox: outbox);

    await tester.tap(find.text('Bị từ chối'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ'));
    await tester.pumpAndSettle();
    expect(find.text('Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Bỏ'));
    await tester.pumpAndSettle();
    expect(await outbox.dead('u1'), isEmpty);
  });

  testWidgets('ngoại tuyến: khoản chi đã đồng bộ không sửa được, có giải thích', (tester) async {
    final store = InMemoryLocalStore();
    await store.putAll(Boxes.groups, {Boxes.detailKey('g1'): groupDetail(members: _members).toJson()});
    await store.putAll(Boxes.expenses, {Boxes.itemKey('g1', 'e1'): expenseJson('e1', 'Ăn trưa', paidBy: 'm1')});
    await _pumpScreen(
      tester,
      detail: groupDetail(members: _members),
      store: store,
      offline: true,
      deviceOffline: true,
      syncApi: FakeSyncApi()..error = connectionError(),
      groups: FakeGroupsService(detail: groupDetail(members: _members))..detailError = connectionError(),
    );

    final edit = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.edit_outlined));
    expect(edit.onPressed, isNull);
    expect(find.byTooltip('Cần có mạng để sửa khoản chi'), findsOneWidget);
  });
```

- [ ] **Step 3: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/core/offline/dead_letter_advice_test.dart test/features/groups/group_detail_screen_test.dart`
Expected: FAIL — file đề xuất chưa có; màn chưa hiện "Chờ đồng bộ".

- [ ] **Step 4: Bảng đề xuất**

```dart
// mobile/lib/core/offline/sync/dead_letter_advice.dart

/// Hành động người dùng chọn cho một khoản chi bị máy chủ từ chối (spec G3-7, Mục 5.3).
enum DeadLetterAction {
  resend('Gửi lại'),
  editAndResend('Sửa và gửi lại'),
  discard('Bỏ');

  const DeadLetterAction(this.label);

  final String label;
}

class DeadLetterAdvice {
  const DeadLetterAdvice(this.message, this.actions, {this.hint});

  final String message;
  final String? hint;
  final List<DeadLetterAction> actions;
}

DeadLetterAdvice adviceFor({int? status, String? code, String? serverMessage}) {
  if (status == 403) return const DeadLetterAdvice('Bạn không còn là thành viên nhóm này', [DeadLetterAction.discard]);
  if (status == 404) return const DeadLetterAdvice('Nhóm không còn tồn tại', [DeadLetterAction.discard]);
  switch (code) {
    case 'GROUP_ARCHIVED':
      return const DeadLetterAdvice(
        'Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến',
        [DeadLetterAction.resend, DeadLetterAction.discard],
        hint: 'Nhờ chủ nhóm bỏ lưu trữ rồi gửi lại.',
      );
    case 'INVALID_PAID_BY':
      return const DeadLetterAdvice(
        'Người trả tiền đã rời nhóm',
        [DeadLetterAction.editAndResend, DeadLetterAction.discard],
        hint: 'Chọn người trả khác rồi gửi lại.',
      );
    case 'INVALID_SPLIT':
      return const DeadLetterAdvice(
        'Có người chịu đã rời nhóm hoặc phần chia không còn hợp lệ',
        [DeadLetterAction.editAndResend, DeadLetterAction.discard],
        hint: 'Sửa phần chia rồi gửi lại.',
      );
  }
  if (status == 400) {
    return DeadLetterAdvice(
      'Dữ liệu không hợp lệ: ${serverMessage ?? ''}',
      const [DeadLetterAction.editAndResend, DeadLetterAction.discard],
    );
  }
  return DeadLetterAdvice(serverMessage ?? 'Máy chủ từ chối khoản chi này', DeadLetterAction.values);
}
```

- [ ] **Step 5: Sheet dòng chờ / chết**

```dart
// mobile/lib/features/groups/presentation/queued_expense_sheet.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/offline/cache/sync_models.dart';
import '../../../core/offline/queue/outbox_store.dart';
import '../../../core/offline/sync/dead_letter_advice.dart';
import '../../../core/router/app_router.dart';
import '../data/groups_service.dart';

/// Sheet của một khoản chi chưa lên máy chủ: đang chờ (Sửa / Xóa) hoặc bị từ chối (đề xuất xử lý).
Future<void> showQueuedExpenseSheet(BuildContext context, {required GroupDetail group, required CachedExpense expense}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _QueuedExpenseSheet(group: group, expense: expense),
    );

class _QueuedExpenseSheet extends ConsumerWidget {
  const _QueuedExpenseSheet({required this.group, required this.expense});

  final GroupDetail group;
  final CachedExpense expense;

  String get _localId => expense.summary.id;

  Future<bool> _confirm(BuildContext context, {required String title, required String message, required String action}) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(BuildContext context, WidgetRef ref, {required String title, required String action}) async {
    final ok = await _confirm(
      context,
      title: title,
      message: 'Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn.',
      action: action,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(outboxStoreProvider).remove(_localId);
      if (context.mounted) Navigator.of(context).pop();
    } on OutboxEditRejected catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _openEditor(BuildContext context, String param) {
    Navigator.of(context).pop();
    context.push('${AppRoute.createExpense}?groupId=${group.id}&$param=$_localId');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sending = expense.syncState == SyncState.sending;
    if (expense.syncState != SyncState.dead) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(expense.summary.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(sending ? 'Khoản chi đang được gửi lên máy chủ' : 'Khoản chi đang chờ gửi lên máy chủ'),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: sending ? null : () => _openEditor(context, 'pendingLocalId'),
                child: const Text('Sửa'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: sending ? null : () => _remove(context, ref, title: 'Xóa khoản chi chưa đồng bộ?', action: 'Xóa'),
                child: const Text('Xóa'),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<OutboxOp?>(
      future: ref.read(outboxStoreProvider).find(_localId),
      builder: (context, snapshot) {
        final op = snapshot.data;
        if (op == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
        final advice = adviceFor(status: op.errorStatus, code: op.errorCode, serverMessage: op.errorMessage);
        final scheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(expense.summary.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Chưa lưu được lên máy chủ', style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(advice.message),
                if (advice.hint != null) ...[
                  const SizedBox(height: 4),
                  Text(advice.hint!, style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 16),
                for (final action in advice.actions) ...[
                  switch (action) {
                    DeadLetterAction.resend => FilledButton(
                        onPressed: () async {
                          await ref.read(outboxStoreProvider).revive(_localId);
                          unawaited(ref.read(outboxSenderProvider).flush());
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        child: Text(action.label),
                      ),
                    DeadLetterAction.editAndResend => FilledButton.tonal(
                        onPressed: () => _openEditor(context, 'deadLocalId'),
                        child: Text(action.label),
                      ),
                    DeadLetterAction.discard => OutlinedButton(
                        onPressed: () => _remove(context, ref, title: 'Bỏ khoản chi này?', action: 'Bỏ'),
                        child: Text(action.label),
                      ),
                  },
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 6: Dòng trong tab Khoản chi**

Trong `group_detail_screen.dart`:
- Import `../../../core/offline/cache/sync_models.dart` và `queued_expense_sheet.dart`.
- `_buildList`: tính `final offline = !ref.watch(deviceOnlineProvider) || ref.watch(networkStatusProvider) == NetworkStatus.offline;` rồi đổi vòng dựng dòng:

```dart
        for (final item in data.items.take(_visibleCount))
          _ExpenseRow(
            group: widget.group,
            expense: item,
            myMemberId: myMemberId,
            myUserId: myUserId,
            offline: offline,
            onEdited: (_) {
              ref.read(groupSyncEngineProvider).refresh(widget.group.id);
            },
          ),
```

- `_ExpenseRow`: thay field `final ExpenseSummary item;` bằng `final CachedExpense expense;` cộng `final bool offline;`, thêm `ExpenseSummary get item => expense.summary;` để thân hàm cũ vẫn dùng `item`. Trong `build`:
  - Bọc `Container` gốc bằng:

```dart
    final queued = expense.syncState != SyncState.synced;
    final dead = expense.syncState == SyncState.dead;
    return GestureDetector(
      onTap: queued ? () => showQueuedExpenseSheet(context, group: group, expense: expense) : null,
      child: Container(
        // ... giữ nguyên, chỉ đổi decoration:
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: dead ? Border.all(color: colorScheme.error) : null,
        ),
```

  - Thay `_StatusChip(status: item.status)` bằng `queued ? _SyncChip(state: expense.syncState) : _StatusChip(status: item.status)`.
  - Text số tiền: thêm `decoration: dead ? TextDecoration.lineThrough : null` vào `TextStyle`.
  - Nút sửa — chỉ cho dòng đã đồng bộ, vô hiệu khi ngoại tuyến:

```dart
                  if (!queued && myUserId != null && item.createdByUserId == myUserId)
                    IconButton(
                      tooltip: offline ? 'Cần có mạng để sửa khoản chi' : 'Sửa khoản chi',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: offline
                          ? null
                          : () => context
                              .push('${AppRoute.createExpense}?groupId=${group.id}&expenseId=${item.id}')
                              .then((result) {
                                if (result is ExpenseChangeResult) onEdited(result.summary);
                              }),
                    ),
```

- Thêm widget cuối file:

```dart
class _SyncChip extends StatelessWidget {
  const _SyncChip({required this.state});

  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label, color) = switch (state) {
      SyncState.sending => (Icons.sync_rounded, 'Đang gửi…', scheme.onSurfaceVariant),
      SyncState.dead => (Icons.error_outline_rounded, 'Chưa lưu được lên máy chủ', scheme.error),
      _ => (Icons.schedule_rounded, 'Chờ đồng bộ', scheme.onSurfaceVariant),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
```

- [ ] **Step 7: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/core/offline test/features/groups && flutter analyze`
Expected: PASS (5 ca đề xuất, 5 ca màn hình mới, mọi ca cũ).

- [ ] **Step 8: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/sync/dead_letter_advice.dart mobile/lib/features/groups/presentation mobile/test/core/offline/dead_letter_advice_test.dart mobile/test/features/groups/group_detail_screen_test.dart
git commit -m "feat(groups): show pending and rejected expenses with recovery actions"
```

---

### Task 9: Tab Nhật ký — lưu trang mới nhất để xem ngoại tuyến

**Files:**
- Create: `mobile/lib/core/offline/cache/ledger_cache.dart`
- Modify: `mobile/lib/features/groups/data/ledger_service.dart` (`toJson`)
- Modify: `mobile/lib/core/offline/cache/repositories.dart` (`GroupsRepository.watchLedger`)
- Modify: `mobile/lib/core/offline/cache/group_sync_engine.dart:137-141` (`_purge`)
- Modify: `mobile/lib/features/groups/presentation/ledger_tab.dart:10-12,119-141`
- Test: `mobile/test/features/groups/ledger_tab_test.dart`, `mobile/test/core/offline/group_sync_engine_test.dart`

**Interfaces:**
- Consumes: `Boxes.ledgerKey` (Task 2), `localStoreProvider`, `groupsRepositoryProvider`, `deviceOnlineProvider`.
- Produces: `LedgerEntry.toJson()`, `LedgerPage.toJson()`; `class CachedLedger { LedgerPage page; DateTime fetchedAt; }`; `Future<void> saveLedger(LocalStore store, String groupId, LedgerPage page, {DateTime? now})`; `Stream<CachedLedger?> GroupsRepository.watchLedger(String groupId)`.

- [ ] **Step 1: Viết test (đỏ)**

Trong `ledger_tab_test.dart`:
- Thêm import `package:group_expense/core/offline/cache/network_status.dart`, `package:group_expense/core/offline/cache/offline_providers.dart`, `package:group_expense/core/offline/storage/local_store.dart`, `../../support/in_memory_local_store.dart`, `../../support/offline_fakes.dart`.
- `FakeLedgerService` thêm `Object? error;` và trong `getLedger`: `if (error != null) throw error!;`.
- `_pumpTab` nhận thêm `InMemoryLocalStore? store, Object? error, bool deviceOnline = true` và thêm overrides:

```dart
      overrides: [
        ledgerServiceProvider.overrideWithValue(FakeLedgerService(page)..error = error),
        localStoreProvider.overrideWithValue(store ?? InMemoryLocalStore()),
        deviceOnlineProvider.overrideWith(deviceOnline ? _DeviceOnline.new : _DeviceOffline.new),
      ],
```

  với hai notifier `_DeviceOnline` / `_DeviceOffline` như ở `group_detail_screen_test.dart`.
- Test mới:

```dart
  testWidgets('tải được thì lưu trang vào kho; ngoại tuyến mở lại vẫn xem được kèm mốc cập nhật', (tester) async {
    final store = InMemoryLocalStore();
    final group = _detailWith([_member('u1', 'An')]);
    final page = LedgerPage(
      items: [
        LedgerEntry(
          id: 'e1',
          groupId: 'group-1',
          actorUserId: 'u1',
          action: 'GROUP_CREATED',
          targetType: 'group',
          targetId: 'group-1',
          beforeData: null,
          afterData: const {'name': 'Đà Lạt'},
          createdAt: DateTime.utc(2026, 10, 1),
        ),
      ],
      total: 1,
      limit: 20,
      offset: 0,
    );
    await _pumpTab(tester, group: group, page: page, store: store);
    expect(await store.get(Boxes.groups, Boxes.ledgerKey('group-1')), isNotNull);

    await tester.pumpWidget(const SizedBox());
    await _pumpTab(tester, group: group, page: page, store: store, error: connectionError(), deviceOnline: false);
    expect(find.text('Tạo nhóm'), findsOneWidget);
    expect(find.textContaining('Nhật ký cập nhật lúc'), findsOneWidget);
  });

  testWidgets('ngoại tuyến và chưa có bản lưu → trạng thái rỗng có ý nghĩa', (tester) async {
    await _pumpTab(
      tester,
      group: _detailWith(const []),
      page: const LedgerPage(items: [], total: 0, limit: 20, offset: 0),
      error: connectionError(),
      deviceOnline: false,
    );
    expect(
      find.text('Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.'),
      findsOneWidget,
    );
  });
```

Thêm vào `group_sync_engine_test.dart`, trong test `'403 khi lấy chi tiết nhóm …'` trước `await engine.refresh('g1');`:

```dart
    await store.putAll(Boxes.groups, {Boxes.ledgerKey('g1'): {'items': <dynamic>[], 'total': 0}});
```

và sau các `expect` cũ:

```dart
    expect(await store.get(Boxes.groups, Boxes.ledgerKey('g1')), isNull);
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/features/groups/ledger_tab_test.dart test/core/offline/group_sync_engine_test.dart`
Expected: FAIL — kho không có key nhật ký; `_purge` không xóa nó.

- [ ] **Step 3: `toJson` và bộ nhớ nhật ký**

`ledger_service.dart` — thêm vào `LedgerEntry`:

```dart
  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'actorUserId': actorUserId,
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'beforeData': beforeData,
        'afterData': afterData,
        'createdAt': createdAt.toIso8601String(),
      };
```

và vào `LedgerPage`:

```dart
  Map<String, dynamic> toJson() => {
        'items': [for (final e in items) e.toJson()],
        'total': total,
        'limit': limit,
        'offset': offset,
      };
```

```dart
// mobile/lib/core/offline/cache/ledger_cache.dart
import '../../../features/groups/data/ledger_service.dart';
import '../storage/local_store.dart';

/// Trang nhật ký mới nhất đã tải, để xem khi ngoại tuyến (spec G3-7, Mục 6.4).
class CachedLedger {
  const CachedLedger({required this.page, required this.fetchedAt});

  final LedgerPage page;
  final DateTime fetchedAt;

  factory CachedLedger.fromJson(Map<String, dynamic> json) => CachedLedger(
        page: LedgerPage.fromJson(json),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      );
}

Future<void> saveLedger(LocalStore store, String groupId, LedgerPage page, {DateTime? now}) =>
    store.putAll(Boxes.groups, {
      Boxes.ledgerKey(groupId): {...page.toJson(), 'fetchedAt': (now ?? DateTime.now()).toUtc().toIso8601String()},
    });
```

`repositories.dart` — import `ledger_cache.dart`, thêm vào `GroupsRepository`:

```dart
  Stream<CachedLedger?> watchLedger(String groupId) => _watchStore(_store, const [Boxes.groups], () async {
        final json = await _store.get(Boxes.groups, Boxes.ledgerKey(groupId));
        return json == null ? null : CachedLedger.fromJson(json);
      });
```

`group_sync_engine.dart` — trong `_purge`, đổi dòng xóa chi tiết nhóm:

```dart
    await _store.deleteAll(Boxes.groups, [Boxes.detailKey(groupId), Boxes.ledgerKey(groupId)]);
```

- [ ] **Step 4: Tab Nhật ký**

`ledger_tab.dart` — import `../../../core/offline/cache/ledger_cache.dart`, `../../../core/offline/cache/network_status.dart`, `../../../core/offline/cache/offline_providers.dart`, `../../../core/widgets/app_error_view.dart`, `../../../core/widgets/empty_state_view.dart`. Thay `_ledgerProvider` bằng hai provider:

```dart
/// Tải trang mới nhất và ghi đè bản lưu; màn hình luôn đọc bản lưu.
final _ledgerFetchProvider = FutureProvider.autoDispose.family<void, String>((ref, groupId) async {
  final page = await ref.watch(ledgerServiceProvider).getLedger(groupId);
  await saveLedger(ref.read(localStoreProvider), groupId, page);
});

final _cachedLedgerProvider = StreamProvider.autoDispose.family<CachedLedger?, String>(
  (ref, groupId) => ref.watch(groupsRepositoryProvider).watchLedger(groupId),
);
```

Thay `LedgerTab.build`:

```dart
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fetch = ref.watch(_ledgerFetchProvider(group.id));
    final cached = ref.watch(_cachedLedgerProvider(group.id)).value;

    if (cached != null) {
      if (cached.page.items.isEmpty) return const EmptyStateView();
      // Lượt tải mới lỗi (thường là mất mạng) → đang xem bản lưu, nói rõ mốc của nó.
      return _LedgerList(group: group, page: cached.page, staleAt: fetch.hasError ? cached.fetchedAt : null);
    }
    if (fetch.hasError) {
      final offline = !ref.watch(deviceOnlineProvider) || ref.watch(networkStatusProvider) == NetworkStatus.offline;
      return offline
          ? const EmptyStateView(
              message: 'Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải.',
              icon: Icons.cloud_off_rounded,
            )
          : AppErrorView(failure: fetch.error!, onRetry: () => ref.invalidate(_ledgerFetchProvider(group.id)));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [for (var i = 0; i < 5; i++) const SkeletonListTile()],
    );
  }
```

`_LedgerList` — thêm `final DateTime? staleAt;` (tham số `this.staleAt`), và chèn ngay sau `const SizedBox(height: 12),` đầu danh sách:

```dart
        if (staleAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Nhật ký cập nhật lúc ${formatDateTimeForDisplay(staleAt!.toLocal())}',
              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
          ),
```

Xóa import `async_value_view.dart` nếu không còn dùng.

- [ ] **Step 5: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/features/groups test/core/offline && flutter analyze`
Expected: PASS — gồm 6 ca nhật ký cũ (không truyền `store` → kho trống, tải thành công rồi đọc bản lưu) và 2 ca mới.

- [ ] **Step 6: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/core/offline/cache mobile/lib/features/groups mobile/test/features/groups/ledger_tab_test.dart mobile/test/core/offline/group_sync_engine_test.dart
git commit -m "feat(ledger): keep the latest ledger page for offline viewing"
```

---

### Task 10: QT-22 — nút thanh toán vô hiệu khi ngoại tuyến

**Files:**
- Modify: `mobile/lib/features/balances/presentation/settlement_plan_screen.dart:543-620`
- Test: `mobile/test/features/balances/settlement_plan_screen_test.dart`

**Interfaces:**
- Consumes: `networkStatusProvider`.

- [ ] **Step 1: Viết test (đỏ)**

Trong `settlement_plan_screen_test.dart`:
- Import `package:group_expense/core/offline/cache/network_status.dart`.
- `_overrides` nhận thêm `bool offline = false` và thêm override `networkStatusProvider.overrideWith(offline ? _Offline.new : _Online.new)` (hai notifier như các file test khác).
- Test:

```dart
  testWidgets('ngoại tuyến: nút tạo yêu cầu thanh toán vô hiệu, kèm giải thích', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '30000', 'b': '-30000'}), service: _RecordingBalancesService(), offline: true),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tạo yêu cầu thanh toán'));
    expect(button.onPressed, isNull);
    expect(find.text('Cần có mạng để thực hiện'), findsOneWidget);
  });

  testWidgets('mất mạng trong lúc sheet yêu cầu đang mở → nút Gửi yêu cầu vô hiệu kèm lý do', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(summary: finance({'me': '30000', 'b': '-30000'}), service: _RecordingBalancesService()),
      child: MaterialApp(home: SettlementPlanScreen(group: detail())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo yêu cầu thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debtor-b')));
    await tester.enterText(find.byKey(const Key('amount')), '10000');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(tester.element(find.byType(SettlementPlanScreen)));
    container.read(networkStatusProvider.notifier).set(NetworkStatus.offline);
    await tester.pumpAndSettle();

    final send = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gửi yêu cầu'));
    expect(send.onPressed, isNull);
    expect(find.text('Cần có mạng để thực hiện'), findsWidgets);
  });
```

- [ ] **Step 2: Chạy, xác nhận đỏ**

Run: `cd mobile && flutter test test/features/balances/settlement_plan_screen_test.dart`
Expected: ca đầu PASS (hành vi sẵn có), ca thứ hai FAIL — nút gửi vẫn bấm được.

- [ ] **Step 3: Cài đặt**

`settlement_plan_screen.dart`:
- `class _RequestSheet extends StatefulWidget` → `ConsumerStatefulWidget`; `State<_RequestSheet> createState()` → `ConsumerState<_RequestSheet> createState()`; `class _RequestSheetState extends State<_RequestSheet>` → `extends ConsumerState<_RequestSheet>`.
- `_blockedReason` nhận thêm cờ và kiểm đầu tiên:

```dart
  String? _blockedReason(String cap, {required bool offline}) {
    if (offline) return 'Cần có mạng để thực hiện'; // QT-22
    if (widget.debtors.isEmpty) return 'Không có thành viên nào đang nợ nhóm';
    // ... giữ nguyên
```

- Trong `build` của sheet:

```dart
    final offline = ref.watch(networkStatusProvider) == NetworkStatus.offline;
    final reason = _blockedReason(cap, offline: offline);
```

- [ ] **Step 4: Chạy, xác nhận xanh**

Run: `cd mobile && flutter test test/features/balances && flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit (điểm dừng — hỏi người dùng)**

```bash
git add mobile/lib/features/balances/presentation/settlement_plan_screen.dart mobile/test/features/balances/settlement_plan_screen_test.dart
git commit -m "fix(balances): block sending a settlement request when going offline (QT-22)"
```

---

### Task 11: Kiểm tra cuối và kiểm thủ công

**Files:** không sửa code (chỉ sửa nếu phát hiện lỗi — khi đó quay lại task tương ứng).

- [ ] **Step 1: Chạy toàn bộ**

Run: `cd mobile && flutter analyze && flutter test`
Expected: analyze 0 lỗi; mọi test PASS.
Run: `cd backend && npm run lint && npm test && npm run test:integration`
Expected: PASS (tích hợp cần Docker — ghi rõ nếu không chạy được).

- [ ] **Step 2: Đọc mã xác nhận khóa sinh lúc xếp hàng**

Run: `cd mobile && grep -rn "_newLocalId\|idempotencyKey:" lib`
Expected: `_newLocalId()` chỉ được gọi trong `OutboxStore.enqueueCreate`; `idempotencyKey:` chỉ truyền `op.localId` trong `OutboxSender`. Ghi kết quả vào báo cáo.

- [ ] **Step 3: Kiểm thủ công trên Android thật (spec Mục 8.4)**

1. Bật chế độ máy bay → tạo 2 khoản chi → thấy 2 dòng "Chờ đồng bộ", số dư có nhãn tạm tính.
2. Cài đặt → Ứng dụng → **Buộc dừng** app → mở lại → 2 dòng vẫn còn.
3. Tắt chế độ máy bay → hai dòng tự thành dòng thường, không bấm gì.
4. Kiểm trên máy chủ (Swagger `GET /groups/:id/expenses` hoặc DB): đúng 2 khoản chi mới, không trùng.
5. Bật chế độ máy bay → tạo 1 khoản chi → đăng xuất → đăng nhập tài khoản khác (không thấy khoản đó) → đăng xuất → đăng nhập lại tài khoản cũ → tắt chế độ máy bay → khoản chi hiện lại và được gửi lên.
6. Ngoại tuyến: tab Nhật ký vẫn hiện trang đã xem kèm "Nhật ký cập nhật lúc …"; nút sửa khoản chi đã đồng bộ bị vô hiệu; nút "Tạo yêu cầu thanh toán" bị vô hiệu.

Ghi kết quả từng bước vào báo cáo; bước nào không làm được thì nói rõ.

- [ ] **Step 4: Đánh dấu "Xong khi" của plan Đợt 3**

Trong `docs/superpowers/plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md`, mục G3-7, tick bốn ô "Xong khi" tương ứng với kết quả thật (chỉ tick ô đã có bằng chứng).

- [ ] **Step 5: Commit (điểm dừng — hỏi người dùng)**

```bash
git add docs/superpowers/plans/2026-09-02-dot-3-diem-nhan-ky-thuat.md
git commit -m "docs(plan): mark G3-7 done criteria"
```
