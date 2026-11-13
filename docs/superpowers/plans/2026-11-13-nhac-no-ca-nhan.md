# Nhắc nợ cá nhân — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Mục tiêu:** Mọi thành viên xem được danh sách người đang nợ mình (có phân trang), chọn một, một số hoặc tất cả để gửi thông báo nhắc nợ, mỗi cặp chủ nợ – người nợ tối đa một lần mỗi ngày.

**Kiến trúc:** Backend thêm bảng `personal_debt_reminders` (khoá chính `(creditor_member_id, debtor_member_id, sent_on)`), hai hàm `listDebtors` và `remindDebtors` trong `DebtRemindersService`, hai route trong `RecurringController`. "Ai nợ tôi" lấy từ `suggestSettlements` lọc theo `toMemberId`. Mobile thêm màn `DebtReminderScreen` có phân trang, mở từ nút "Nhắc nợ" ở trang nhóm, thay hộp thoại nhắc cả nhóm của chủ nhóm.

**Công nghệ:** NestJS + TypeORM + Postgres (backend), Flutter + Riverpod + Dio (mobile), Jest, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-13-nhac-no-ca-nhan-design.md`

## Ràng buộc chung

- Chữ hiển thị cho người dùng và chú thích viết tiếng Việt có dấu đầy đủ.
- **Không tự `git commit`.** Mỗi bước "Commit" nghĩa là: dừng lại, tóm tắt thay đổi, hỏi người dùng, chỉ commit khi được đồng ý.
- Test mobile chạy tuần tự: `flutter test -j 1 …` (chạy song song bị treo, lỗi có sẵn).
- Test tích hợp backend: `npm run test:integration -- <tên file>`; dùng `DATABASE_URL` trong `.env` (Neon) nếu có, global setup tự chạy migration.
- Giữ nguyên kiểu xuống dòng (LF/CRLF) của từng file khi sửa.
- Lỗi xác thực body trả 400 với `errorCode` `BAD_REQUEST` (mặc định của `AllExceptionsFilter`), không tạo mã mới.
- Ngày "hôm nay" luôn tính bằng `vietnamDateKey(now)` trong `backend/src/modules/recurring/vietnam-time.ts`.
- Loại thông báo: `DEBT_REMINDER` (đã có, bắt buộc, TTL 24 giờ). Mẫu nội dung: `{Tên chủ nợ} nhắc bạn trả {formatVnd(số tiền)} trong nhóm {tên nhóm}.`, tiêu đề `Nhắc nợ`.

## Bản đồ file

| File | Việc |
|---|---|
| `backend/src/database/migrations/1757700060000-CreatePersonalDebtReminders.ts` | Tạo mới: bảng `personal_debt_reminders` |
| `backend/src/modules/recurring/entities/personal-debt-reminder.entity.ts` | Tạo mới: entity của bảng trên |
| `backend/src/modules/recurring/dto/debt-reminders.dto.ts` | Tạo mới: `RemindDebtorsDto`, `DebtorItemDto`, `DebtorPageDto`, `RemindDebtorsResultDto` |
| `backend/src/modules/recurring/dto/debt-reminders.dto.spec.ts` | Tạo mới: test xác thực body |
| `backend/src/modules/recurring/debt-reminders.service.ts` | Sửa: thêm `listDebtors`, `remindDebtors`; xoá `remindNow` |
| `backend/src/modules/recurring/debt-reminders.service.spec.ts` | Sửa: harness có thêm repo mới; test cho hai hàm mới; xoá test `remindNow` |
| `backend/src/modules/recurring/recurring.controller.ts` | Sửa: route `GET groups/:id/debtors`, đổi route `POST groups/:id/debt-reminders` |
| `backend/src/modules/recurring/recurring.controller.spec.ts` | Sửa: hai route không yêu cầu vai trò chủ nhóm |
| `backend/src/modules/recurring/recurring.module.ts` | Sửa: đăng ký entity mới |
| `backend/src/test-support/integration-module.ts` | Sửa: thêm entity mới vào `ENTITIES` |
| `backend/src/modules/recurring/personal-debt-reminders.integration.spec.ts` | Tạo mới: test trên Postgres thật |
| `mobile/lib/features/recurring/domain/debt_reminder_models.dart` | Tạo mới: `DebtorItem`, `DebtorPage`, `RemindResult`, `remindResultMessage` |
| `mobile/lib/features/recurring/data/recurring_service.dart` | Sửa: `listDebtors`, `remindDebtors` mới |
| `mobile/test/features/recurring/recurring_service_test.dart` | Sửa: test hai hàm mới |
| `mobile/lib/features/recurring/presentation/debt_reminder_screen.dart` | Tạo mới: màn Nhắc nợ |
| `mobile/test/features/recurring/debt_reminder_screen_test.dart` | Tạo mới: widget test màn Nhắc nợ |
| `mobile/lib/features/groups/presentation/group_detail_screen.dart` | Sửa: nút Nhắc nợ cho mọi thành viên, mở màn mới |
| `mobile/test/features/groups/group_detail_screen_test.dart` | Sửa: test nút Nhắc nợ |

---

### Task 1: Bảng, entity và DTO

**Files:**
- Create: `backend/src/database/migrations/1757700060000-CreatePersonalDebtReminders.ts`
- Create: `backend/src/modules/recurring/entities/personal-debt-reminder.entity.ts`
- Create: `backend/src/modules/recurring/dto/debt-reminders.dto.ts`
- Create: `backend/src/modules/recurring/dto/debt-reminders.dto.spec.ts`
- Modify: `backend/src/modules/recurring/recurring.module.ts` (mảng `TypeOrmModule.forFeature`)
- Modify: `backend/src/test-support/integration-module.ts` (mảng `ENTITIES`)

**Interfaces:**
- Produces: `PersonalDebtReminderEntity { creditorMemberId: string; debtorMemberId: string; sentOn: string }`; `RemindDebtorsDto { debtorMemberIds?: string[]; all?: boolean }`; `DebtorItemDto { memberId; displayName; avatarUrl: string | null; amount: string; remindedToday: boolean }`; `DebtorPageDto { items: DebtorItemDto[]; page: number; limit: number; total: number }`; `RemindDebtorsResultDto { sent: string[]; alreadyReminded: string[]; notOwing: string[] }`; hằng `MAX_REMIND_IDS = 100`.

- [ ] **Step 1: Viết test DTO (sẽ fail vì chưa có file DTO)**

`backend/src/modules/recurring/dto/debt-reminders.dto.spec.ts`:

```ts
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { RemindDebtorsDto } from './debt-reminders.dto';

const errorsOf = (body: object) => validate(plainToInstance(RemindDebtorsDto, body));
const uuid = (n: number) => `00000000-0000-4000-8000-${n.toString().padStart(12, '0')}`;

describe('RemindDebtorsDto', () => {
  it('nhận danh sách 1–100 UUID không trùng', async () => {
    expect(await errorsOf({ debtorMemberIds: [uuid(1)] })).toHaveLength(0);
    expect(await errorsOf({ debtorMemberIds: Array.from({ length: 100 }, (_, i) => uuid(i)) })).toHaveLength(0);
  });

  it('nhận all = true', async () => {
    expect(await errorsOf({ all: true })).toHaveLength(0);
  });

  it.each([
    ['mảng rỗng', { debtorMemberIds: [] }],
    ['quá 100 ID', { debtorMemberIds: Array.from({ length: 101 }, (_, i) => uuid(i)) }],
    ['ID trùng', { debtorMemberIds: [uuid(1), uuid(1)] }],
    ['không phải UUID', { debtorMemberIds: ['abc'] }],
    ['all = false', { all: false }]
  ])('từ chối %s', async (_label, body) => {
    expect(await errorsOf(body)).not.toHaveLength(0);
  });
});
```

Ghi chú: việc "gửi cả hai trường" hoặc "không gửi trường nào" do service chặn (Task 2), vì class-validator không có sẵn luật loại trừ nhau giữa hai trường.

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd backend && npx jest src/modules/recurring/dto/debt-reminders.dto.spec.ts`
Expected: FAIL, `Cannot find module './debt-reminders.dto'`.

- [ ] **Step 3: Viết DTO**

`backend/src/modules/recurring/dto/debt-reminders.dto.ts`:

```ts
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ArrayMaxSize, ArrayMinSize, ArrayUnique, Equals, IsArray, IsOptional, IsUUID } from 'class-validator';

export const MAX_REMIND_IDS = 100;

/** Gửi đúng MỘT trong hai trường — service chặn trường hợp có cả hai hoặc không có trường nào. */
export class RemindDebtorsDto {
  @ApiPropertyOptional({
    type: [String],
    description: `UUID thành viên cần nhắc (1–${MAX_REMIND_IDS}, không trùng). Không gửi cùng \`all\`.`
  })
  @IsOptional()
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(MAX_REMIND_IDS)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  debtorMemberIds?: string[];

  @ApiPropertyOptional({ description: 'true = nhắc mọi người đang nợ mình. Không gửi cùng `debtorMemberIds`.', example: true })
  @IsOptional()
  @Equals(true)
  all?: boolean;
}

export class DebtorItemDto {
  @ApiProperty({ description: 'UUID thành viên đang nợ mình' })
  memberId: string;

  @ApiProperty({ example: 'Hà' })
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'MoneyString — số tiền người này cần trả mình theo gợi ý thanh toán', example: '500000' })
  amount: string;

  @ApiProperty({ description: 'Mình đã nhắc người này hôm nay (giờ VN)' })
  remindedToday: boolean;
}

export class DebtorPageDto {
  @ApiProperty({ type: [DebtorItemDto] })
  items: DebtorItemDto[];

  @ApiProperty({ example: 1 })
  page: number;

  @ApiProperty({ example: 20 })
  limit: number;

  @ApiProperty({ description: 'Tổng số người đang nợ mình', example: 12 })
  total: number;
}

export class RemindDebtorsResultDto {
  @ApiProperty({ type: [String], description: 'Đã gửi nhắc' })
  sent: string[];

  @ApiProperty({ type: [String], description: 'Mình đã nhắc hôm nay rồi — không gửi lại' })
  alreadyReminded: string[];

  @ApiProperty({ type: [String], description: 'Không còn nợ mình / không thuộc nhóm / chính mình — bỏ qua' })
  notOwing: string[];
}
```

- [ ] **Step 4: Chạy test DTO, xác nhận pass**

Run: `cd backend && npx jest src/modules/recurring/dto/debt-reminders.dto.spec.ts`
Expected: PASS (7 test).

- [ ] **Step 5: Viết entity**

`backend/src/modules/recurring/entities/personal-debt-reminder.entity.ts`:

```ts
import { Entity, PrimaryColumn } from 'typeorm';

/**
 * Một dòng = chủ nợ này đã nhắc người nợ này vào ngày này (giờ VN). Khoá chính ghép là cơ chế chống nhắc
 * quá 1 lần/cặp/ngày, kể cả khi hai request chạy song song (spec nhắc nợ cá nhân, Mục 3.1).
 */
@Entity('personal_debt_reminders')
export class PersonalDebtReminderEntity {
  @PrimaryColumn({ name: 'creditor_member_id', type: 'uuid' })
  creditorMemberId: string;

  @PrimaryColumn({ name: 'debtor_member_id', type: 'uuid' })
  debtorMemberId: string;

  @PrimaryColumn({ name: 'sent_on', type: 'date' })
  sentOn: string;
}
```

- [ ] **Step 6: Viết migration**

`backend/src/database/migrations/1757700060000-CreatePersonalDebtReminders.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Spec 2026-11-13 (nhắc nợ cá nhân), Mục 3.1. Khoá chính ghép chặn một chủ nợ nhắc cùng một người nợ quá
 * 1 lần/ngày (giờ VN), kể cả khi hai request chạy song song (INSERT … ON CONFLICT DO NOTHING RETURNING).
 * Không có group_id vì member_id vốn đã gắn với một nhóm.
 */
export class CreatePersonalDebtReminders1757700060000 implements MigrationInterface {
  name = 'CreatePersonalDebtReminders1757700060000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "personal_debt_reminders" (
        "creditor_member_id" uuid NOT NULL,
        "debtor_member_id" uuid NOT NULL,
        "sent_on" date NOT NULL,
        CONSTRAINT "PK_personal_debt_reminders" PRIMARY KEY ("creditor_member_id", "debtor_member_id", "sent_on"),
        CONSTRAINT "FK_personal_debt_reminders_creditor" FOREIGN KEY ("creditor_member_id")
          REFERENCES "group_members" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_personal_debt_reminders_debtor" FOREIGN KEY ("debtor_member_id")
          REFERENCES "group_members" ("id") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "personal_debt_reminders"`);
  }
}
```

- [ ] **Step 7: Đăng ký entity**

Trong `backend/src/modules/recurring/recurring.module.ts`, thêm import và thêm vào mảng `forFeature`:

```ts
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';
// …
    TypeOrmModule.forFeature([
      RecurringRuleEntity,
      RecurringRunEntity,
      DebtReminderSendEntity,
      PersonalDebtReminderEntity,
      GroupMemberEntity,
      ExpenseCategoryEntity
    ]),
```

Trong `backend/src/test-support/integration-module.ts`, thêm import `PersonalDebtReminderEntity` từ `'src/modules/recurring/entities/personal-debt-reminder.entity'` và thêm `PersonalDebtReminderEntity,` ngay sau `DebtReminderSendEntity,` trong mảng `ENTITIES`.

- [ ] **Step 8: Kiểm kiểu**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json`
Expected: không có lỗi.

- [ ] **Step 9: Commit (hỏi người dùng trước)**

```bash
git add backend/src/database/migrations/1757700060000-CreatePersonalDebtReminders.ts backend/src/modules/recurring/entities/personal-debt-reminder.entity.ts backend/src/modules/recurring/dto/debt-reminders.dto.ts backend/src/modules/recurring/dto/debt-reminders.dto.spec.ts backend/src/modules/recurring/recurring.module.ts backend/src/test-support/integration-module.ts
git commit -m "feat(recurring): bảng personal_debt_reminders và DTO nhắc nợ cá nhân"
```

---

### Task 2: Service `listDebtors` và `remindDebtors`

**Files:**
- Modify: `backend/src/modules/recurring/debt-reminders.service.ts`
- Modify: `backend/src/modules/recurring/debt-reminders.service.spec.ts`

**Interfaces:**
- Consumes: `PersonalDebtReminderEntity`, `RemindDebtorsDto`, `DebtorPageDto`, `RemindDebtorsResultDto` (Task 1); `BalancesService.getSettlementSuggestions(groupId): Promise<{ suggestions: { fromMemberId; toMemberId; amount }[] }>`; `GroupsService.getActiveMembers`, `assertGroupWritable`, `findGroupOrThrow`; `UsersService.findByIds(ids): Promise<{ id; displayName; avatarUrl }[]>`; `NotificationsService.notifyAfterCommit(build)`.
- Produces:
  - `DebtRemindersService.listDebtors(creditor: Pick<GroupMemberEntity, 'id' | 'groupId' | 'userId'>, page: number, limit: number, now?: Date): Promise<DebtorPageDto>`
  - `DebtRemindersService.remindDebtors(creditor: Pick<GroupMemberEntity, 'id' | 'groupId' | 'userId'>, dto: RemindDebtorsDto, now?: Date): Promise<RemindDebtorsResultDto>`
  - Tham số constructor thứ 6 (cuối): `@InjectRepository(PersonalDebtReminderEntity) personalRepo: Repository<PersonalDebtReminderEntity>`.
  - Xoá `remindNow`.

- [ ] **Step 1: Sửa harness cũ và viết test mới (sẽ fail)**

Trong `debt-reminders.service.spec.ts`:

1. Thêm import:

```ts
import { BadRequestException } from '@nestjs/common';
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';
```

2. Trong `makeHarness`, thêm tham số thứ 6 khi tạo service (harness cũ không dùng tới):

```ts
  const service = new DebtRemindersService(
    sendRepo as unknown as Repository<DebtReminderSendEntity>,
    balancesService as unknown as BalancesService,
    groupsService as unknown as GroupsService,
    usersService as unknown as UsersService,
    notificationsService as unknown as NotificationsService,
    {} as Repository<PersonalDebtReminderEntity>
  );
```

3. Xoá test `'remindNow kiểm nhóm còn ghi được trước khi nhắc'`.

4. Thêm vào cuối file:

```ts
const NOW = new Date('2026-11-13T05:00:00.000Z'); // 12:00 giờ VN → sentOn '2026-11-13'
const AN = { id: 'm-an', groupId: GROUP_ID, userId: 'u-an' };

/** An là chủ nợ. `remindedToday` = các debtor An đã nhắc hôm nay; `fresh` = các debtor INSERT chèn được. */
function makePersonalHarness(
  suggestions: { fromMemberId: string; toMemberId: string; amount: string }[],
  opts: { remindedToday?: string[]; fresh?: string[] } = {}
) {
  const insertQuery = {
    insert: jest.fn().mockReturnThis(),
    values: jest.fn().mockReturnThis(),
    orIgnore: jest.fn().mockReturnThis(),
    returning: jest.fn().mockReturnThis(),
    execute: jest
      .fn()
      .mockResolvedValue({ raw: (opts.fresh ?? []).map((debtor_member_id) => ({ debtor_member_id })) })
  };
  const personalRepo = {
    find: jest.fn().mockResolvedValue((opts.remindedToday ?? []).map((debtorMemberId) => ({ debtorMemberId }))),
    createQueryBuilder: jest.fn(() => insertQuery)
  };
  const balancesService = { getSettlementSuggestions: jest.fn().mockResolvedValue({ suggestions }) };
  const groupsService = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    findGroupOrThrow: jest.fn().mockResolvedValue({ id: GROUP_ID, name: 'Phòng 302' }),
    getActiveMembers: jest.fn().mockResolvedValue([
      { id: 'm-an', userId: 'u-an' },
      { id: 'm-binh', userId: 'u-binh' },
      { id: 'm-chi', userId: 'u-chi' },
      { id: 'm-dung', userId: 'u-dung' }
    ])
  };
  const usersService = {
    findByIds: jest.fn((ids: string[]) =>
      Promise.resolve(
        [
          { id: 'u-an', displayName: 'An', avatarUrl: null },
          { id: 'u-binh', displayName: 'Bình', avatarUrl: 'https://a/b.png' },
          { id: 'u-chi', displayName: 'Chi', avatarUrl: null },
          { id: 'u-dung', displayName: 'Dũng', avatarUrl: null }
        ].filter((u) => ids.includes(u.id))
      )
    )
  };
  const notificationsService = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
  const service = new DebtRemindersService(
    {} as Repository<DebtReminderSendEntity>,
    balancesService as unknown as BalancesService,
    groupsService as unknown as GroupsService,
    usersService as unknown as UsersService,
    notificationsService as unknown as NotificationsService,
    personalRepo as unknown as Repository<PersonalDebtReminderEntity>
  );
  return { service, insertQuery, personalRepo, groupsService, notificationsService };
}

// Bình nợ An 100k, Chi nợ An 300k, Dũng nợ An 100k; Chi còn nợ Bình (không liên quan An).
const SUGGESTIONS = [
  { fromMemberId: 'm-binh', toMemberId: 'm-an', amount: '100000' },
  { fromMemberId: 'm-chi', toMemberId: 'm-an', amount: '300000' },
  { fromMemberId: 'm-chi', toMemberId: 'm-binh', amount: '50000' },
  { fromMemberId: 'm-dung', toMemberId: 'm-an', amount: '100000' }
];

describe('DebtRemindersService.listDebtors', () => {
  it('chỉ lấy người nợ mình, nhiều tiền trước, bằng tiền thì theo memberId; cắt trang và đếm tổng', async () => {
    const { service } = makePersonalHarness(SUGGESTIONS);

    const page1 = await service.listDebtors(AN, 1, 2, NOW);
    const page2 = await service.listDebtors(AN, 2, 2, NOW);

    expect(page1.items.map((i) => i.memberId)).toEqual(['m-chi', 'm-binh']);
    expect(page2.items.map((i) => i.memberId)).toEqual(['m-dung']);
    expect(page1).toMatchObject({ page: 1, limit: 2, total: 3 });
    expect(page1.items[1]).toEqual({
      memberId: 'm-binh',
      displayName: 'Bình',
      avatarUrl: 'https://a/b.png',
      amount: '100000',
      remindedToday: false
    });
  });

  it('đánh cờ remindedToday theo các dòng hôm nay của chính mình', async () => {
    const { service, personalRepo } = makePersonalHarness(SUGGESTIONS, { remindedToday: ['m-chi'] });

    const page = await service.listDebtors(AN, 1, 20, NOW);

    expect(page.items.map((i) => [i.memberId, i.remindedToday])).toEqual([
      ['m-chi', true],
      ['m-binh', false],
      ['m-dung', false]
    ]);
    const [[query]] = personalRepo.find.mock.calls as [[{ where: Record<string, unknown> }]];
    expect(query.where).toMatchObject({ creditorMemberId: 'm-an', sentOn: '2026-11-13' });
  });

  it('không ai nợ mình: trang rỗng, không truy vấn bảng nhắc', async () => {
    const { service, personalRepo } = makePersonalHarness([]);

    await expect(service.listDebtors(AN, 1, 20, NOW)).resolves.toEqual({ items: [], page: 1, limit: 20, total: 0 });
    expect(personalRepo.find).not.toHaveBeenCalled();
  });
});

describe('DebtRemindersService.remindDebtors', () => {
  it('phân loại sent / alreadyReminded / notOwing (gồm chính mình và người không nợ mình)', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi'] });

    const result = await service.remindDebtors(AN, { debtorMemberIds: ['m-chi', 'm-binh', 'm-an', 'm-x'] }, NOW);

    expect(result).toEqual({ sent: ['m-chi'], alreadyReminded: ['m-binh'], notOwing: ['m-an', 'm-x'] });
    expect(insertQuery.values).toHaveBeenCalledWith([
      { creditorMemberId: 'm-an', debtorMemberId: 'm-chi', sentOn: '2026-11-13' },
      { creditorMemberId: 'm-an', debtorMemberId: 'm-binh', sentOn: '2026-11-13' }
    ]);
  });

  it('all = true lấy mọi người đang nợ mình, kể cả ngoài trang đầu', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi', 'm-binh', 'm-dung'] });

    const result = await service.remindDebtors(AN, { all: true }, NOW);

    expect(result).toEqual({ sent: ['m-chi', 'm-binh', 'm-dung'], alreadyReminded: [], notOwing: [] });
    expect(insertQuery.values).toHaveBeenCalledTimes(1);
  });

  it('gửi thông báo theo mẫu cho người vừa được ghi, sau commit', async () => {
    const { service, notificationsService } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi'] });

    await service.remindDebtors(AN, { debtorMemberIds: ['m-chi'] }, NOW);

    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    await expect(build()).resolves.toEqual([
      {
        type: 'DEBT_REMINDER',
        recipientIds: ['u-chi'],
        title: 'Nhắc nợ',
        body: 'An nhắc bạn trả 300.000đ trong nhóm Phòng 302.',
        data: { type: 'DEBT_REMINDER', groupId: GROUP_ID }
      }
    ]);
  });

  it('không ai được ghi mới thì không gửi gì', async () => {
    const { service, notificationsService } = makePersonalHarness(SUGGESTIONS, { fresh: [] });

    await service.remindDebtors(AN, { debtorMemberIds: ['m-chi'] }, NOW);

    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('không ai trong yêu cầu còn nợ mình: không INSERT', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS);

    const result = await service.remindDebtors(AN, { debtorMemberIds: ['m-x'] }, NOW);

    expect(result).toEqual({ sent: [], alreadyReminded: [], notOwing: ['m-x'] });
    expect(insertQuery.execute).not.toHaveBeenCalled();
  });

  it.each([
    ['cả hai trường', { all: true, debtorMemberIds: ['m-chi'] }],
    ['không trường nào', {}]
  ])('từ chối body có %s', async (_label, dto) => {
    const { service } = makePersonalHarness(SUGGESTIONS);

    await expect(service.remindDebtors(AN, dto, NOW)).rejects.toBeInstanceOf(BadRequestException);
  });

  it('kiểm nhóm còn ghi được trước khi nhắc', async () => {
    const { service, groupsService } = makePersonalHarness(SUGGESTIONS);
    groupsService.assertGroupWritable.mockRejectedValue(new Error('Nhóm đã lưu trữ, không thể chỉnh sửa'));

    await expect(service.remindDebtors(AN, { all: true }, NOW)).rejects.toThrow('Nhóm đã lưu trữ');
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd backend && npx jest src/modules/recurring/debt-reminders.service.spec.ts`
Expected: FAIL. TypeScript báo `listDebtors` / `remindDebtors` không tồn tại và constructor nhận sai số tham số.

- [ ] **Step 3: Sửa service**

Trong `debt-reminders.service.ts`:

1. Thay khối import đầu file bằng:

```ts
import { BadRequestException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { formatMoney, parseMoney, SettlementSuggestion } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
import { DebtorPageDto, RemindDebtorsDto, RemindDebtorsResultDto } from './dto/debt-reminders.dto';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';
import { vietnamDateKey } from './vietnam-time';

type Creditor = Pick<GroupMemberEntity, 'id' | 'groupId' | 'userId'>;
type MemberProfile = { userId: string; displayName: string; avatarUrl: string | null };
```

2. Sửa chú thích lớp cho đúng hiện trạng: thay câu "Dùng chung cho lịch DEBT_REMINDER của vòng quét và nút "Nhắc nợ" của chủ nhóm." bằng "`sendDebtReminders` phục vụ lịch DEBT_REMINDER của vòng quét; `listDebtors`/`remindDebtors` phục vụ nút "Nhắc nợ" cá nhân (spec 2026-11-13) — hạn mức riêng, theo cặp chủ nợ – người nợ."

3. Thêm tham số cuối vào constructor:

```ts
    private readonly notificationsService: NotificationsService,
    @InjectRepository(PersonalDebtReminderEntity)
    private readonly personalRepo: Repository<PersonalDebtReminderEntity>
  ) {}
```

4. Xoá nguyên hàm `remindNow` (cả chú thích phía trên).

5. Thêm vào cuối lớp (sau `sendDebtReminders`):

```ts
  /** Nút "Nhắc nợ" cá nhân: một trang người đang nợ `creditor`, kèm cờ đã nhắc hôm nay. */
  async listDebtors(creditor: Creditor, page: number, limit: number, now: Date = new Date()): Promise<DebtorPageDto> {
    const owed = await this.debtsOwedTo(creditor);
    const slice = owed.slice((page - 1) * limit, page * limit);
    const memberIds = slice.map((s) => s.fromMemberId);
    const [reminded, profiles] = await Promise.all([
      this.remindedToday(creditor.id, memberIds, now),
      this.profilesOf(creditor.groupId, memberIds)
    ]);
    return {
      items: slice.map((s) => ({
        memberId: s.fromMemberId,
        displayName: profiles.get(s.fromMemberId)?.displayName ?? 'Thành viên',
        avatarUrl: profiles.get(s.fromMemberId)?.avatarUrl ?? null,
        amount: s.amount,
        remindedToday: reminded.has(s.fromMemberId)
      })),
      page,
      limit,
      total: owed.length
    };
  }

  /**
   * Gửi nhắc cho những người được chọn (hoặc tất cả). Máy chủ tính lại danh sách người đang nợ ngay lúc này;
   * khoá chính `(chủ nợ, người nợ, ngày)` chặn nhắc lặp kể cả khi hai request chạy song song.
   */
  async remindDebtors(creditor: Creditor, dto: RemindDebtorsDto, now: Date = new Date()): Promise<RemindDebtorsResultDto> {
    if ((dto.all === true) === (dto.debtorMemberIds !== undefined)) {
      throw new BadRequestException('Gửi đúng một trong hai: debtorMemberIds hoặc all');
    }
    await this.groupsService.assertGroupWritable(creditor.groupId);

    const amountOf = new Map((await this.debtsOwedTo(creditor)).map((s) => [s.fromMemberId, s.amount]));
    const requested = dto.all ? [...amountOf.keys()] : (dto.debtorMemberIds ?? []);
    const targets = requested.filter((id) => amountOf.has(id));
    const notOwing = requested.filter((id) => !amountOf.has(id));
    if (targets.length === 0) return { sent: [], alreadyReminded: [], notOwing };

    const sentOn = vietnamDateKey(now);
    const inserted = await this.personalRepo
      .createQueryBuilder()
      .insert()
      .values(targets.map((debtorMemberId) => ({ creditorMemberId: creditor.id, debtorMemberId, sentOn })))
      .orIgnore()
      .returning('debtor_member_id')
      .execute();
    const fresh = new Set((inserted.raw as { debtor_member_id: string }[]).map((row) => row.debtor_member_id));
    const sent = targets.filter((id) => fresh.has(id));
    const alreadyReminded = targets.filter((id) => !fresh.has(id));

    if (sent.length > 0) {
      this.notificationsService.notifyAfterCommit(async () => {
        const group = await this.groupsService.findGroupOrThrow(creditor.groupId);
        const [creditorUser] = await this.usersService.findByIds([creditor.userId]);
        const creditorName = creditorUser?.displayName ?? 'Một thành viên';
        const profiles = await this.profilesOf(creditor.groupId, sent);
        return sent.flatMap((id) => {
          const debtor = profiles.get(id);
          const amount = amountOf.get(id);
          if (!debtor || !amount) return [];
          return [
            {
              type: 'DEBT_REMINDER' as const,
              recipientIds: [debtor.userId],
              title: 'Nhắc nợ',
              body: `${creditorName} nhắc bạn trả ${formatVnd(amount)} trong nhóm ${group.name}.`,
              data: { type: 'DEBT_REMINDER', groupId: creditor.groupId }
            }
          ];
        });
      });
    }
    return { sent, alreadyReminded, notOwing };
  }

  /** Các dòng gợi ý thanh toán trả cho `creditor`: nhiều tiền trước, bằng tiền thì theo memberId (thứ tự cố định). */
  private async debtsOwedTo(creditor: Creditor): Promise<SettlementSuggestion[]> {
    const { suggestions } = await this.balancesService.getSettlementSuggestions(creditor.groupId);
    return suggestions
      .filter((s) => s.toMemberId === creditor.id)
      .sort((a, b) => {
        const diff = parseMoney(b.amount) - parseMoney(a.amount);
        if (diff !== 0n) return diff > 0n ? 1 : -1;
        return a.fromMemberId < b.fromMemberId ? -1 : a.fromMemberId > b.fromMemberId ? 1 : 0;
      });
  }

  private async remindedToday(creditorMemberId: string, debtorMemberIds: string[], now: Date): Promise<Set<string>> {
    if (debtorMemberIds.length === 0) return new Set();
    const rows = await this.personalRepo.find({
      where: { creditorMemberId, debtorMemberId: In(debtorMemberIds), sentOn: vietnamDateKey(now) }
    });
    return new Set(rows.map((row) => row.debtorMemberId));
  }

  /** memberId → tài khoản, tên, ảnh của các thành viên còn trong nhóm thuộc `memberIds`. */
  private async profilesOf(groupId: string, memberIds: string[]): Promise<Map<string, MemberProfile>> {
    if (memberIds.length === 0) return new Map();
    const members = (await this.groupsService.getActiveMembers(groupId)).filter((m) => memberIds.includes(m.id));
    const users = members.length > 0 ? await this.usersService.findByIds(members.map((m) => m.userId)) : [];
    const userById = new Map(users.map((u) => [u.id, u]));
    return new Map(
      members.map((m) => {
        const user = userById.get(m.userId);
        return [m.id, { userId: m.userId, displayName: user?.displayName ?? 'Thành viên', avatarUrl: user?.avatarUrl ?? null }];
      })
    );
  }
```

Nếu `formatMoney` không còn dùng ở đâu trong file sau khi sửa thì giữ nguyên (hàm `sendDebtReminders` vẫn dùng). Không đụng vào `sendDebtReminders`.

- [ ] **Step 4: Chạy test, xác nhận pass**

Run: `cd backend && npx jest src/modules/recurring/debt-reminders.service.spec.ts`
Expected: PASS. 4 test cũ của `sendDebtReminders` + 10 test mới.

- [ ] **Step 5: Lint và kiểm kiểu**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx eslint src/modules/recurring`
Expected: không có lỗi. Nếu `tsc` báo lỗi ở `recurring.controller.ts` (vẫn gọi `remindNow`) thì đó là việc của Task 3, làm tiếp Task 3 rồi chạy lại.

- [ ] **Step 6: Commit (hỏi người dùng trước)** — gộp với Task 3 vì controller phải sửa cùng lúc mới biên dịch được.

---

### Task 3: Controller và test tích hợp

**Files:**
- Modify: `backend/src/modules/recurring/recurring.controller.ts:168-180` (route nhắc nợ cũ) và khối import
- Modify: `backend/src/modules/recurring/recurring.controller.spec.ts:33-38`
- Create: `backend/src/modules/recurring/personal-debt-reminders.integration.spec.ts`

**Interfaces:**
- Consumes: `DebtRemindersService.listDebtors`, `remindDebtors` (Task 2); `PageNumberPaginationQueryDto` từ `src/common/dto/pagination-query.dto` (có `page`, `limit`, mặc định 1 và 20).
- Produces: `GET /groups/:id/debtors?page&limit` → `DebtorPageDto`; `POST /groups/:id/debt-reminders` body `RemindDebtorsDto` → 200 `RemindDebtorsResultDto`. Cả hai cho mọi thành viên đang ở trong nhóm.

- [ ] **Step 1: Sửa test controller (sẽ fail)**

Trong `recurring.controller.spec.ts`, thay test `'chỉ chủ nhóm được bấm nhắc nợ'` bằng:

```ts
  it.each(['remindDebtors', 'listDebtors'])('%s: mọi thành viên gọi được, không yêu cầu vai trò chủ nhóm', (name) => {
    const handler = Object.getOwnPropertyDescriptor(RecurringController.prototype, name)?.value as () => void;
    expect(handler).toBeDefined();
    expect(Reflect.getMetadata(REQUIRE_GROUP_ROLE_KEY, handler)).toBeUndefined();
  });
```

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd backend && npx jest src/modules/recurring/recurring.controller.spec.ts`
Expected: FAIL. `listDebtors` không tồn tại; `remindDebtors` vẫn có metadata `'OWNER'`.

- [ ] **Step 3: Sửa controller**

Thêm vào khối import (`Query` vào import từ `@nestjs/common`):

```ts
import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { PageNumberPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { DebtorPageDto, RemindDebtorsDto, RemindDebtorsResultDto } from './dto/debt-reminders.dto';
```

Thay nguyên route `@Post('groups/:id/debt-reminders')` cũ (từ decorator đến hết hàm `remindDebtors`) bằng:

```ts
  @Get('groups/:id/debtors')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Người đang nợ mình trong nhóm (phân trang số trang)',
    description:
      'Lấy từ gợi ý thanh toán của cả nhóm, lọc các dòng trả cho mình. Sắp theo số tiền giảm dần, bằng tiền thì theo memberId. `remindedToday` = mình đã nhắc người này hôm nay (giờ VN).',
    responseType: DebtorPageDto,
    params: [GROUP_ID_PARAM]
  })
  listDebtors(@CurrentMembership() membership: GroupMemberEntity, @Query() query: PageNumberPaginationQueryDto) {
    return this.debtRemindersService.listDebtors(membership, query.page ?? 1, query.limit ?? 20);
  }

  @Post('groups/:id/debt-reminders')
  @HttpCode(HttpStatus.OK)
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Nhắc nợ những người đang nợ mình',
    description:
      'Gửi đúng một trong hai: `debtorMemberIds` (1–100) hoặc `all: true`. Mỗi cặp chủ nợ – người nợ tối đa 1 tin/ngày (giờ VN). Kết quả chia ba nhóm: sent, alreadyReminded, notOwing.',
    bodyType: RemindDebtorsDto,
    responseType: RemindDebtorsResultDto,
    params: [GROUP_ID_PARAM]
  })
  remindDebtors(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: RemindDebtorsDto) {
    return this.debtRemindersService.remindDebtors(membership, dto);
  }
```

Sau khi sửa, nếu `RequireRole` và `GroupMemberRole` vẫn được các route khác dùng thì giữ import; nếu không thì xoá (eslint sẽ báo).

- [ ] **Step 4: Chạy test controller và toàn bộ unit test**

Run: `cd backend && npx prettier --write src/modules/recurring src/database/migrations/1757700060000-CreatePersonalDebtReminders.ts && npx jest src/modules/recurring && npx tsc --noEmit -p tsconfig.json && npx eslint src/modules/recurring`
Expected: PASS, không lỗi kiểu, không lỗi lint (prettier tự xuống dòng các câu dài trong mã mẫu của Task 2).

- [ ] **Step 5: Viết test tích hợp**

`backend/src/modules/recurring/personal-debt-reminders.integration.spec.ts`:

```ts
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import {
  createIntegrationModule,
  eventually,
  membershipOf,
  seedExpense,
  seedGroup
} from 'src/test-support/integration-module';
import { DebtRemindersService } from './debt-reminders.service';

describe('Nhắc nợ cá nhân — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let reminders: DebtRemindersService;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [DebtRemindersService] });
    ds = moduleRef.get(DataSource);
    reminders = moduleRef.get(DebtRemindersService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const remindersOf = (userId: string) =>
    ds.query<{ id: string }[]>(`SELECT id FROM notifications WHERE user_id = $1 AND type = 'DEBT_REMINDER'`, [userId]);

  /** A trả 300.000 chia đều 3 người → B, C mỗi người nợ A 100.000. */
  async function oneCreditor() {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    await seedExpense(expenses, {
      groupId,
      payerUserId: userIds[0],
      payerMemberId: memberIds[0],
      participantMemberIds: memberIds,
      amount: '300000'
    });
    return { userIds, memberIds, a: await membershipOf(ds, groupId, userIds[0]) };
  }

  it('liệt kê người nợ mình có phân trang; nhắc xong thì cờ remindedToday bật', async () => {
    const { memberIds, a } = await oneCreditor();

    const page1 = await reminders.listDebtors(a, 1, 1);
    const page2 = await reminders.listDebtors(a, 2, 1);
    expect(page1.total).toBe(2);
    expect([page1.items[0].memberId, page2.items[0].memberId].sort()).toEqual([memberIds[1], memberIds[2]].sort());
    expect(page1.items[0]).toMatchObject({ amount: '100000', remindedToday: false });

    await reminders.remindDebtors(a, { debtorMemberIds: [page1.items[0].memberId] });

    const after = await reminders.listDebtors(a, 1, 20);
    const flags = Object.fromEntries(after.items.map((i) => [i.memberId, i.remindedToday]));
    expect(flags).toEqual({ [page1.items[0].memberId]: true, [page2.items[0].memberId]: false });
  });

  it('nhắc lần hai trong ngày → alreadyReminded, không thêm thông báo; chính mình → notOwing', async () => {
    const { userIds, memberIds, a } = await oneCreditor();

    const first = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] });
    const second = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1], memberIds[0]] });

    expect(first).toEqual({ sent: [memberIds[1]], alreadyReminded: [], notOwing: [] });
    expect(second).toEqual({ sent: [], alreadyReminded: [memberIds[1]], notOwing: [memberIds[0]] });
    await eventually(async () => expect(await remindersOf(userIds[1])).toHaveLength(1));
  });

  it('hai chủ nợ cùng nhắc một người nợ trong ngày: cả hai đều gửi được', async () => {
    const { groupId, userIds, memberIds } = await seedGroup(ds, 3);
    // A trả 100.000 cho C, B trả 100.000 cho C → C nợ A 100.000 và nợ B 100.000.
    for (const payer of [0, 1]) {
      await seedExpense(expenses, {
        groupId,
        payerUserId: userIds[payer],
        payerMemberId: memberIds[payer],
        participantMemberIds: [memberIds[2]],
        amount: '100000'
      });
    }
    const a = await membershipOf(ds, groupId, userIds[0]);
    const b = await membershipOf(ds, groupId, userIds[1]);

    const byA = await reminders.remindDebtors(a, { all: true });
    const byB = await reminders.remindDebtors(b, { all: true });

    expect(byA.sent).toEqual([memberIds[2]]);
    expect(byB.sent).toEqual([memberIds[2]]);
    await eventually(async () => expect(await remindersOf(userIds[2])).toHaveLength(2));
  });

  it('sang ngày mới (giờ VN) thì nhắc lại được', async () => {
    const { memberIds, a } = await oneCreditor();
    const today = new Date('2026-11-13T05:00:00.000Z');
    const tomorrow = new Date('2026-11-14T05:00:00.000Z');

    await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }, today);
    const next = await reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }, tomorrow);

    expect(next.sent).toEqual([memberIds[1]]);
  });

  it('hai request song song cùng cặp: đúng một request gửi', async () => {
    const { memberIds, a } = await oneCreditor();

    const results = await Promise.all([
      reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] }),
      reminders.remindDebtors(a, { debtorMemberIds: [memberIds[1]] })
    ]);

    expect(results.flatMap((r) => r.sent)).toEqual([memberIds[1]]);
    expect(results.flatMap((r) => r.alreadyReminded)).toEqual([memberIds[1]]);
  });
});
```

- [ ] **Step 6: Chạy test tích hợp**

Run: `cd backend && npm run test:integration -- personal-debt-reminders.integration debt-reminders.integration recurring-schema.integration`
Expected: PASS. Global setup tự chạy migration `1757700060000` lên DB test trước.

Nếu ca "hai chủ nợ" fail vì `seedExpense` không nhận danh sách chia một người, đổi `participantMemberIds` thành `[memberIds[payer], memberIds[2]]` và `amount` thành `'200000'` (vẫn ra C nợ mỗi người 100.000).

- [ ] **Step 7: Chạy toàn bộ unit test backend**

Run: `cd backend && npx jest`
Expected: PASS toàn bộ.

- [ ] **Step 8: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/recurring/debt-reminders.service.ts backend/src/modules/recurring/debt-reminders.service.spec.ts backend/src/modules/recurring/recurring.controller.ts backend/src/modules/recurring/recurring.controller.spec.ts backend/src/modules/recurring/personal-debt-reminders.integration.spec.ts
git commit -m "feat(recurring): API nhắc nợ cá nhân có phân trang, giới hạn theo cặp mỗi ngày"
```

---

### Task 4: Mobile — model và tầng dữ liệu

**Files:**
- Create: `mobile/lib/features/recurring/domain/debt_reminder_models.dart`
- Modify: `mobile/lib/features/recurring/data/recurring_service.dart` (hàm `remindDebtors` cuối lớp)
- Modify: `mobile/test/features/recurring/recurring_service_test.dart` (test `'các lệnh còn lại gọi đúng path'` và thêm test mới)

**Interfaces:**
- Produces:
  - `class DebtorItem { String memberId; String displayName; String? avatarUrl; String amount; bool remindedToday; }`
  - `class DebtorPage { List<DebtorItem> items; int page; int limit; int total; int get pageCount; }`
  - `class RemindResult { List<String> sent; List<String> alreadyReminded; List<String> notOwing; }`
  - `String remindResultMessage(RemindResult r)`
  - `RecurringService.listDebtors(String groupId, {int page = 1, int limit = 20}) → Future<DebtorPage>`
  - `RecurringService.remindDebtors(String groupId, {List<String>? memberIds, bool all = false}) → Future<RemindResult>`

- [ ] **Step 1: Viết test (sẽ fail)**

Trong `recurring_service_test.dart`:

1. Thêm import: `import 'package:group_expense/features/recurring/domain/debt_reminder_models.dart';`
2. Trong test `'các lệnh còn lại gọi đúng path'`, xoá dòng `await service.remindDebtors('g1');` và dòng `'POST /groups/g1/debt-reminders',`.
3. Thêm vào cuối `main()`:

```dart
  test('listDebtors gửi page/limit và đọc trang', () async {
    final fake = fakeDio({
      'items': [
        {'memberId': 'm1', 'displayName': 'Hà', 'avatarUrl': null, 'amount': '500000', 'remindedToday': true},
      ],
      'page': 2,
      'limit': 20,
      'total': 21,
    });

    final page = await RecurringService(dio: fake.dio).listDebtors('g1', page: 2);

    expect(fake.requests.single.path, '/groups/g1/debtors');
    expect(fake.requests.single.queryParameters, {'page': 2, 'limit': 20});
    expect(page.items.single.displayName, 'Hà');
    expect(page.items.single.remindedToday, isTrue);
    expect(page.pageCount, 2);
  });

  test('remindDebtors gửi danh sách ID hoặc all, đọc kết quả ba nhóm', () async {
    final fake = fakeDio({
      'sent': ['m1'],
      'alreadyReminded': ['m2'],
      'notOwing': <String>[],
    });
    final service = RecurringService(dio: fake.dio);

    final result = await service.remindDebtors('g1', memberIds: ['m1', 'm2']);
    await service.remindDebtors('g1', all: true);

    expect(fake.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /groups/g1/debt-reminders',
      'POST /groups/g1/debt-reminders',
    ]);
    expect(fake.requests[0].data, {
      'debtorMemberIds': ['m1', 'm2'],
    });
    expect(fake.requests[1].data, {'all': true});
    expect(result.sent, ['m1']);
    expect(result.alreadyReminded, ['m2']);
  });

  test('remindResultMessage chỉ ghép phần khác 0', () {
    expect(
      remindResultMessage(const RemindResult(sent: ['a', 'b', 'c'], alreadyReminded: ['d'], notOwing: ['e'])),
      'Đã gửi 3 người · 1 người đã được nhắc trước đó · 1 người đã hết nợ',
    );
    expect(remindResultMessage(const RemindResult(sent: ['a'], alreadyReminded: [], notOwing: [])), 'Đã gửi 1 người');
    expect(remindResultMessage(const RemindResult(sent: [], alreadyReminded: [], notOwing: [])), 'Không có ai để nhắc');
  });

  test('DebtorPage.pageCount: rỗng vẫn là 1 trang', () {
    expect(const DebtorPage(items: [], page: 1, limit: 20, total: 0).pageCount, 1);
    expect(const DebtorPage(items: [], page: 1, limit: 20, total: 40).pageCount, 2);
  });
```

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd mobile && flutter test -j 1 test/features/recurring/recurring_service_test.dart`
Expected: FAIL, lỗi biên dịch vì chưa có `debt_reminder_models.dart` và `listDebtors`.

- [ ] **Step 3: Viết model**

`mobile/lib/features/recurring/domain/debt_reminder_models.dart`:

```dart
/// Một người đang nợ mình (spec nhắc nợ cá nhân, Mục 3.2).
class DebtorItem {
  const DebtorItem({
    required this.memberId,
    required this.displayName,
    required this.avatarUrl,
    required this.amount,
    required this.remindedToday,
  });

  factory DebtorItem.fromJson(Map<String, dynamic> json) => DebtorItem(
        memberId: json['memberId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        amount: json['amount'] as String,
        remindedToday: json['remindedToday'] as bool,
      );

  final String memberId;
  final String displayName;
  final String? avatarUrl;
  final String amount;
  final bool remindedToday;
}

class DebtorPage {
  const DebtorPage({required this.items, required this.page, required this.limit, required this.total});

  factory DebtorPage.fromJson(Map<String, dynamic> json) => DebtorPage(
        items: (json['items'] as List<dynamic>).map((e) => DebtorItem.fromJson(e as Map<String, dynamic>)).toList(),
        page: json['page'] as int,
        limit: json['limit'] as int,
        total: json['total'] as int,
      );

  final List<DebtorItem> items;
  final int page;
  final int limit;
  final int total;

  /// Không ai nợ vẫn tính là 1 trang để thanh phân trang hiện "Trang 1 / 1".
  int get pageCount => total == 0 ? 1 : (total + limit - 1) ~/ limit;
}

class RemindResult {
  const RemindResult({required this.sent, required this.alreadyReminded, required this.notOwing});

  factory RemindResult.fromJson(Map<String, dynamic> json) {
    List<String> ids(String key) => (json[key] as List<dynamic>).cast<String>();
    return RemindResult(sent: ids('sent'), alreadyReminded: ids('alreadyReminded'), notOwing: ids('notOwing'));
  }

  final List<String> sent;
  final List<String> alreadyReminded;
  final List<String> notOwing;
}

/// Câu báo sau khi gửi — chỉ nêu phần khác 0, để người dùng biết đúng ai đã thật sự nhận tin.
String remindResultMessage(RemindResult r) {
  final parts = [
    if (r.sent.isNotEmpty) 'Đã gửi ${r.sent.length} người',
    if (r.alreadyReminded.isNotEmpty) '${r.alreadyReminded.length} người đã được nhắc trước đó',
    if (r.notOwing.isNotEmpty) '${r.notOwing.length} người đã hết nợ',
  ];
  return parts.isEmpty ? 'Không có ai để nhắc' : parts.join(' · ');
}
```

- [ ] **Step 4: Sửa service**

Trong `recurring_service.dart`, thêm import `import '../domain/debt_reminder_models.dart';` và thay hàm `remindDebtors` cũ (cả chú thích) bằng:

```dart
  /// Một trang người đang nợ mình trong nhóm.
  Future<DebtorPage> listDebtors(String groupId, {int page = 1, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/debtors',
      queryParameters: {'page': page, 'limit': limit},
    );
    return DebtorPage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }

  /// Nhắc những người đã chọn, hoặc tất cả (`all: true`) — máy chủ tự tính lại danh sách khi `all`.
  Future<RemindResult> remindDebtors(String groupId, {List<String>? memberIds, bool all = false}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/debt-reminders',
      data: all ? {'all': true} : {'debtorMemberIds': memberIds},
    );
    return RemindResult.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
```

- [ ] **Step 5: Chạy test, xác nhận pass**

Run: `cd mobile && flutter test -j 1 test/features/recurring/recurring_service_test.dart`
Expected: PASS.

`flutter analyze` lúc này sẽ báo lỗi ở `group_detail_screen.dart` và `group_detail_screen_test.dart` (vẫn gọi `remindDebtors` kiểu cũ). Task 6 sửa; không commit riêng Task 4 để tránh để repo ở trạng thái không biên dịch được.

---

### Task 5: Mobile — màn Nhắc nợ

**Files:**
- Create: `mobile/lib/features/recurring/presentation/debt_reminder_screen.dart`
- Create: `mobile/test/features/recurring/debt_reminder_screen_test.dart`

**Interfaces:**
- Consumes: `recurringServiceProvider`, `RecurringService.listDebtors`, `remindDebtors`, `DebtorPage`, `RemindResult`, `remindResultMessage` (Task 4); `connectivityStateProvider`, `ConnectivityState` (`core/offline/cache/network_status.dart`); `userMessage` (`core/error/app_failure.dart`); `formatVndForDisplay` (`core/format/formatters.dart`).
- Produces: `DebtReminderScreen({required String groupId, required String groupName})`.

- [ ] **Step 1: Viết widget test (sẽ fail)**

`mobile/test/features/recurring/debt_reminder_screen_test.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/features/recurring/data/recurring_service.dart';
import 'package:group_expense/features/recurring/domain/debt_reminder_models.dart';
import 'package:group_expense/features/recurring/presentation/debt_reminder_screen.dart';

DebtorItem debtor(String id, String name, {bool reminded = false}) =>
    DebtorItem(memberId: id, displayName: name, avatarUrl: null, amount: '100000', remindedToday: reminded);

/// 25 người: trang 1 có 20 người (m0…m19), trang 2 có 5 người (m20…m24). m1 đã được nhắc hôm nay.
class _FakeService extends RecurringService {
  _FakeService({this.total = 25, this.result = const RemindResult(sent: [], alreadyReminded: [], notOwing: [])})
      : super(dio: Dio());

  final int total;
  final RemindResult result;
  final pagesRequested = <int>[];
  final reminds = <({List<String>? ids, bool all})>[];

  @override
  Future<DebtorPage> listDebtors(String groupId, {int page = 1, int limit = 20}) async {
    pagesRequested.add(page);
    final start = (page - 1) * limit;
    final end = (start + limit).clamp(0, total);
    return DebtorPage(
      items: [for (var i = start; i < end; i++) debtor('m$i', 'Người $i', reminded: i == 1)],
      page: page,
      limit: limit,
      total: total,
    );
  }

  @override
  Future<RemindResult> remindDebtors(String groupId, {List<String>? memberIds, bool all = false}) async {
    reminds.add((ids: memberIds, all: all));
    return result;
  }
}

class _Online extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.online;
}

class _Offline extends NetworkStatusNotifier {
  @override
  NetworkStatus build() => NetworkStatus.offline;
}

class _DeviceOnline extends DeviceOnlineNotifier {
  @override
  bool build() => true;
}

class _DeviceOffline extends DeviceOnlineNotifier {
  @override
  bool build() => false;
}

Future<void> pump(WidgetTester tester, _FakeService service, {bool offline = false}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recurringServiceProvider.overrideWithValue(service),
      networkStatusProvider.overrideWith(offline ? _Offline.new : _Online.new),
      deviceOnlineProvider.overrideWith(offline ? _DeviceOffline.new : _DeviceOnline.new),
    ],
    child: const MaterialApp(home: DebtReminderScreen(groupId: 'g1', groupName: 'Đà Lạt')),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hiện tổng số người, trang 1 / 2 và chuyển trang', (tester) async {
    final service = _FakeService();
    await pump(tester, service);

    expect(find.text('25 người đang nợ bạn'), findsOneWidget);
    expect(find.text('Trang 1 / 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 2]);
    expect(find.text('Trang 2 / 2'), findsOneWidget);
    expect(find.text('Người 20'), findsOneWidget);
  });

  testWidgets('người đã nhắc hôm nay bị khoá ô chọn và có nhãn', (tester) async {
    await pump(tester, _FakeService());

    expect(find.text('Đã nhắc hôm nay'), findsOneWidget);
    final tile = tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Người 1'));
    expect(tile.onChanged, isNull);
  });

  testWidgets('danh sách đã chọn giữ qua các trang và gửi đúng ID', (tester) async {
    final service = _FakeService(result: const RemindResult(sent: ['m0', 'm20'], alreadyReminded: [], notOwing: []));
    await pump(tester, service);

    await tester.tap(find.text('Người 0'));
    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Người 20'));
    await tester.pump();
    expect(find.text('Nhắc 2 người đã chọn'), findsOneWidget);

    await tester.tap(find.text('Nhắc 2 người đã chọn'));
    await tester.pumpAndSettle();

    expect(service.reminds.single.ids, ['m0', 'm20']);
    expect(service.reminds.single.all, isFalse);
    expect(find.text('Đã gửi 2 người'), findsOneWidget);
    expect(find.text('Nhắc 0 người đã chọn'), findsOneWidget);
  });

  testWidgets('Nhắc tất cả hỏi xác nhận rồi gửi all', (tester) async {
    final service = _FakeService(result: const RemindResult(sent: ['m0'], alreadyReminded: ['m1'], notOwing: []));
    await pump(tester, service);

    await tester.tap(find.text('Nhắc tất cả'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nhắc tất cả 25 người đang nợ bạn?'), findsOneWidget);
    await tester.tap(find.text('Gửi nhắc nợ'));
    await tester.pumpAndSettle();

    expect(service.reminds.single.all, isTrue);
    expect(find.text('Đã gửi 1 người · 1 người đã được nhắc trước đó'), findsOneWidget);
  });

  testWidgets('không ai nợ: hiện câu trống và ẩn nút gửi', (tester) async {
    await pump(tester, _FakeService(total: 0));

    expect(find.text('Không ai đang nợ bạn trong nhóm này'), findsOneWidget);
    expect(find.text('Nhắc tất cả'), findsNothing);
  });

  testWidgets('mất mạng: nút gửi bị khoá và có lý do', (tester) async {
    await pump(tester, _FakeService(), offline: true);

    expect(find.text('Cần có mạng để nhắc nợ'), findsOneWidget);
    final all = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Nhắc tất cả'));
    expect(all.onPressed, isNull);
  });
}
```

Ghi chú về test mất mạng: `listDebtors` của bản giả vẫn trả dữ liệu dù "mất mạng" (giả lập dữ liệu đã tải xong trước khi rớt mạng); test chỉ kiểm nút gửi bị khoá.

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd mobile && flutter test -j 1 test/features/recurring/debt_reminder_screen_test.dart`
Expected: FAIL, chưa có `debt_reminder_screen.dart`.

- [ ] **Step 3: Viết màn**

`mobile/lib/features/recurring/presentation/debt_reminder_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../data/recurring_service.dart';
import '../domain/debt_reminder_models.dart';

/// Nhắc nợ cá nhân (spec 2026-11-13, Mục 4): người đang nợ mình, phân trang ở máy chủ, chọn rồi gửi.
/// Cờ "Đã nhắc hôm nay" chỉ để hiển thị — máy chủ mới là nơi chặn nhắc lặp và báo lại kết quả thật.
class DebtReminderScreen extends ConsumerStatefulWidget {
  const DebtReminderScreen({required this.groupId, required this.groupName, super.key});

  final String groupId;
  final String groupName;

  @override
  ConsumerState<DebtReminderScreen> createState() => _DebtReminderScreenState();
}

class _DebtReminderScreenState extends ConsumerState<DebtReminderScreen> {
  static const _pageSize = 20;
  static const _maxSelected = 100;

  int _page = 1;
  DebtorPage? _data;
  Object? _error;
  bool _loading = true;
  bool _sending = false;
  final _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(recurringServiceProvider).listDebtors(widget.groupId, page: _page, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _goTo(int page) {
    _page = page;
    _load();
  }

  void _toggle(DebtorItem item, bool? checked) {
    if (checked == true && _selected.length >= _maxSelected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chọn tối đa $_maxSelected người — dùng "Nhắc tất cả" để nhắc hết')),
      );
      return;
    }
    setState(() => checked == true ? _selected.add(item.memberId) : _selected.remove(item.memberId));
  }

  Future<void> _send({required bool all}) async {
    if (all) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nhắc nợ'),
          content: Text(
            'Nhắc tất cả ${_data?.total ?? 0} người đang nợ bạn? Ai đã được bạn nhắc hôm nay sẽ không bị nhắc lại.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Gửi nhắc nợ')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(recurringServiceProvider)
          .remindDebtors(widget.groupId, memberIds: all ? null : _selected.toList(), all: all);
      messenger.showSnackBar(SnackBar(content: Text(remindResultMessage(result))));
      _selected.clear();
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final data = _data;
    final hasDebtors = data != null && data.total > 0;
    final canSend = !offline && !_sending && !_loading;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Nhắc nợ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            Text('Nhóm ${widget.groupName}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
      body: _body(data, scheme),
      bottomNavigationBar: hasDebtors
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (offline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('Cần có mạng để nhắc nợ', style: TextStyle(color: scheme.error, fontSize: 12)),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canSend ? () => _send(all: true) : null,
                            child: const Text('Nhắc tất cả'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: canSend && _selected.isNotEmpty ? () => _send(all: false) : null,
                            child: Text('Nhắc ${_selected.length} người đã chọn'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(DebtorPage? data, ColorScheme scheme) {
    if (_loading && data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(userMessage(_error!), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (data == null || data.total == 0) {
      return const Center(child: Text('Không ai đang nợ bạn trong nhóm này'));
    }
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${data.total} người đang nợ bạn', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: data.items.length,
            itemBuilder: (context, i) {
              final item = data.items[i];
              return Opacity(
                opacity: item.remindedToday ? 0.45 : 1,
                child: CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _selected.contains(item.memberId),
                  onChanged: item.remindedToday ? null : (checked) => _toggle(item, checked),
                  title: Text(item.displayName),
                  subtitle: item.remindedToday ? const Text('Đã nhắc hôm nay') : null,
                  secondary: Text(formatVndForDisplay(item.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              );
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Trang trước',
              icon: const Icon(Icons.chevron_left),
              onPressed: !_loading && _page > 1 ? () => _goTo(_page - 1) : null,
            ),
            Text('Trang $_page / ${data.pageCount}'),
            IconButton(
              tooltip: 'Trang sau',
              icon: const Icon(Icons.chevron_right),
              onPressed: !_loading && _page < data.pageCount ? () => _goTo(_page + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}
```

Lưu ý: khi trang hiện tại trống sau khi gửi (ví dụ người cuối trang cuối vừa hết nợ), `data.items` rỗng nhưng `total > 0`, nên người dùng vẫn bấm "Trang trước" được. Không cần xử lý thêm.

- [ ] **Step 4: Chạy test, xác nhận pass**

Run: `cd mobile && flutter test -j 1 test/features/recurring/debt_reminder_screen_test.dart`
Expected: PASS (6 test).

---

### Task 6: Mobile — nút Nhắc nợ cho mọi thành viên

**Files:**
- Modify: `mobile/lib/features/groups/presentation/group_detail_screen.dart:224-232` (nút) và `:269-290` (hàm `_remindDebtors`)
- Modify: `mobile/test/features/groups/group_detail_screen_test.dart:171-182` (`_FakeRecurringService`) và `:488-506` (hai test nhắc nợ)

**Interfaces:**
- Consumes: `DebtReminderScreen({required String groupId, required String groupName})` (Task 5); `DebtorPage` (Task 4).

- [ ] **Step 1: Sửa test (sẽ fail)**

Trong `group_detail_screen_test.dart`:

1. Thêm import:

```dart
import 'package:group_expense/features/recurring/domain/debt_reminder_models.dart';
import 'package:group_expense/features/recurring/presentation/debt_reminder_screen.dart';
```

2. Trong `_FakeRecurringService`, xoá `remindedGroups` và override `remindDebtors` cũ, thay bằng:

```dart
  @override
  Future<DebtorPage> listDebtors(String groupId, {int page = 1, int limit = 20}) async =>
      DebtorPage(items: const [], page: page, limit: limit, total: 0);
```

3. Thay hai test `'chủ nhóm bấm Nhắc nợ, xác nhận thì gọi API và báo đã gửi'` và `'thành viên thường không thấy nút Nhắc nợ'` bằng:

```dart
  testWidgets('thành viên thường thấy nút Nhắc nợ, bấm thì mở màn Nhắc nợ của nhóm', (tester) async {
    final member = GroupDetail.fromJson({...groupDetail().toJson(), 'myRole': 'MEMBER'});
    await _pumpScreen(tester, detail: member);

    await tester.tap(find.text('Nhắc nợ'));
    await tester.pumpAndSettle();

    expect(find.byType(DebtReminderScreen), findsOneWidget);
    expect(find.text('Nhóm Chuyến đi Đà Lạt'), findsOneWidget);
  });
```

- [ ] **Step 2: Chạy test, xác nhận fail**

Run: `cd mobile && flutter test -j 1 test/features/groups/group_detail_screen_test.dart --plain-name "Nhắc nợ"`
Expected: FAIL, thành viên thường không thấy nút.

- [ ] **Step 3: Sửa trang nhóm**

Trong `group_detail_screen.dart`:

1. Thêm import: `import '../../recurring/presentation/debt_reminder_screen.dart';`
2. Thay khối nút (từ chú thích `// Chỉ chủ nhóm nhắc nợ được …` đến hết `],` của `if (group.isOwner) ...[`) bằng:

```dart
                    const SizedBox(width: 10),
                    _ActionTile(
                      icon: Icons.notifications_none_rounded,
                      label: 'Nhắc nợ',
                      style: _ActionTileStyle.outlined,
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DebtReminderScreen(groupId: group.id, groupName: group.name),
                      )),
                    ),
```

3. Xoá nguyên hàm `_remindDebtors(BuildContext context, WidgetRef ref)`.

- [ ] **Step 4: Phân tích tĩnh và chạy test**

Run: `cd mobile && flutter analyze && flutter test -j 1 test/features/groups/group_detail_screen_test.dart test/features/recurring`
Expected: `No issues found!`, test PASS. Nếu `flutter analyze` báo import thừa trong `group_detail_screen.dart` (ví dụ `recurring_service.dart` nếu chỉ `_remindDebtors` dùng nó) thì xoá import đó; nếu nó còn được `recurring_pending_banner` hay chỗ khác dùng thì giữ.

- [ ] **Step 5: Chạy toàn bộ test mobile**

Run: `cd mobile && flutter test -j 1`
Expected: PASS toàn bộ.

- [ ] **Step 6: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/recurring/domain/debt_reminder_models.dart mobile/lib/features/recurring/data/recurring_service.dart mobile/lib/features/recurring/presentation/debt_reminder_screen.dart mobile/lib/features/groups/presentation/group_detail_screen.dart mobile/test/features/recurring/recurring_service_test.dart mobile/test/features/recurring/debt_reminder_screen_test.dart mobile/test/features/groups/group_detail_screen_test.dart
git commit -m "feat(mobile): màn Nhắc nợ cá nhân có phân trang, mở cho mọi thành viên"
```

---

## Kiểm tra cuối

- [ ] `cd backend && npx jest && npm run test:integration` — PASS toàn bộ.
- [ ] `cd mobile && flutter analyze && flutter test -j 1` — PASS toàn bộ.
- [ ] Đối chiếu spec Mục 5: mọi ca test liệt kê đều có trong Task 1–6.
