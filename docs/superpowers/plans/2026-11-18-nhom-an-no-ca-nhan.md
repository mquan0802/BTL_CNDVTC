# Nhóm ẩn cho nợ ngoài nhóm — kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Thêm tab "Sổ nợ" để ghi khoản (cho mượn hoặc chia tiền) với một hoặc nhiều người bạn mà không cần tạo nhóm. Mọi thứ khác dùng lại nguyên luồng của nhóm.

**Architecture:**
- **Dữ liệu:** mỗi tập người tham gia là một nhóm `groups.kind = 'HIDDEN'`, khóa duy nhất bằng `member_key`. Nhóm ẩn không có chủ nhóm, mọi người đều là `MEMBER`. Nhờ vậy các route `@RequireRole(OWNER)` tự chặn quản trị, chỉ "rời nhóm" phải chặn tay.
- **Backend:** module mới `HiddenGroupsModule` có hai endpoint: `POST /hidden-groups` (tìm hoặc tạo nhóm ẩn) và `GET /hidden-groups/debts` (số nợ ròng với từng người bạn, tính từ gợi ý thanh toán). Bảng tiền không đổi cột nào.
- **Mobile:** tab thứ 5 dùng lại màn thêm khoản chi và màn chi tiết nhóm.

**Tech Stack:** NestJS 11 + TypeORM (Postgres), Jest; Flutter + Riverpod + go_router + Dio.

**Spec:** `docs/superpowers/specs/2026-11-18-nhom-an-no-ca-nhan-design.md`

## Global Constraints

- Tiếng Việt có dấu đầy đủ trong mọi chuỗi giao diện, comment và thông báo lỗi.
- Tiền là `MoneyString`, chỉ tính bằng `BigInt` ở tầng service (QT-24). Trên mobile dùng `BigInt.parse`, hiển thị bằng `formatVndForDisplay`.
- `member_key` = các `user_id` của thành viên (kể cả người gọi), **sắp tăng dần, nối bằng dấu phẩy**.
- `POST /hidden-groups`: `memberUserIds` có 1–20 phần tử, UUID v4, không trùng nhau, không chứa người gọi. Người gọi phải là bạn bè hiện tại của từng người.
- Tên nhóm ẩn = `displayName` các thành viên (sắp theo `member_key`), nối bằng `", "`, cắt ở 150 ký tự.
- Lỗi rời nhóm ẩn: `BusinessException('GROUP_HIDDEN', 'Không thể rời sổ nợ riêng', HttpStatus.CONFLICT)`.
- **Mobile chạy test tuần tự**: `flutter test -j 1`, vì chạy song song bị treo (lỗi có sẵn của repo).
- **Không tự commit:** mỗi bước "Commit" nghĩa là dừng lại, tóm tắt thay đổi và **hỏi người dùng trước khi chạy `git commit`** (quy định trong CLAUDE.md).
- **Test tích hợp chạy migration lên DB trong `backend/.env` (`DATABASE_URL`, Neon `split_mate`).** Trước lần chạy đầu tiên của kế hoạch này phải **hỏi người dùng**, vì Task 1 thêm migration mới vào DB dùng chung.
- Đang ở nhánh `main`. Trước Task 1, tạo nhánh `feat/nhom-an-no-ca-nhan`.

---

## Cấu trúc file

**Backend (tạo mới)** — `backend/src/modules/hidden-groups/`:

| File | Trách nhiệm |
|---|---|
| `hidden-groups.logic.ts` | Hàm thuần: `hiddenMemberKey`, `hiddenGroupName`, `aggregateFriendDebts` |
| `hidden-groups.logic.spec.ts` | Unit test cho hàm thuần (đường tiền) |
| `dto/hidden-groups.dto.ts` | DTO vào/ra của hai endpoint |
| `hidden-groups.service.ts` | `openHiddenGroup`, `listDebts` |
| `hidden-groups.controller.ts` | `POST /hidden-groups`, `GET /hidden-groups/debts` |
| `hidden-groups.module.ts` | Nối Groups, Balances, Friendships, Users |
| `hidden-groups.integration.spec.ts` | Test Postgres thật |

**Backend (sửa):**
- Migration: `database/migrations/1757700063000-AddHiddenGroups.ts` (tạo mới).
- Nhóm: `groups/entities/group.entity.ts`, `groups/interfaces/group.interface.ts`, `groups/dto/group-response.dto.ts`, `groups/groups.service.ts`, `groups/constants/group-error-code.constant.ts`, `groups/ownership/ownership.service.ts`.
- Test của nhóm: `groups/groups.service.spec.ts`, `groups/ownership/ownership.service.spec.ts`.
- Khác: `app.module.ts`, `test-support/integration-module.ts`.

**Mobile (tạo mới)** — `mobile/lib/features/debt_book/`:
- `data/debt_book_service.dart`
- `presentation/debt_book_screen.dart`
- `presentation/pick_friends_sheet.dart`
- Test đặt ở `mobile/test/features/debt_book/`.

**Mobile (sửa):**
- `features/groups/data/groups_service.dart`: thêm `GroupDetail.kind`.
- `features/groups/presentation/group_detail_screen.dart`: ẩn nút cấu hình với nhóm ẩn.
- `core/widgets/main_shell.dart`: thêm tab thứ 5, chống tràn ở khổ hẹp.
- `core/router/app_router.dart`: thêm route `/debt-book` và `/debt-book/:id`.

---

### Task 1: Cột `kind`/`member_key` và trả `kind` trong chi tiết nhóm

**Files:**
- Create: `backend/src/database/migrations/1757700063000-AddHiddenGroups.ts`
- Modify: `backend/src/modules/groups/entities/group.entity.ts`
- Modify: `backend/src/modules/groups/interfaces/group.interface.ts` (interface `GroupDetail`)
- Modify: `backend/src/modules/groups/dto/group-response.dto.ts` (class `GroupDetailResponseDto`)
- Modify: `backend/src/modules/groups/groups.service.ts:88-109` (`getGroupDetail`)
- Test: `backend/src/modules/groups/groups.service.spec.ts` (khối `describe('getGroupDetail'`)

**Interfaces:**
- Produces: `GroupEntity.kind: 'GROUP' | 'HIDDEN'`, `GroupEntity.memberKey: string | null`, `GroupDetail.kind`. JSON chi tiết nhóm có thêm `"kind"`.

- [ ] **Step 0: Tạo nhánh**

```bash
git switch -c feat/nhom-an-no-ca-nhan
```

- [ ] **Step 1: Viết test hỏng**

Thêm vào cuối khối `describe('getGroupDetail', () => {` trong `groups.service.spec.ts`:

```ts
    it('trả kind để mobile nhận ra nhóm ẩn', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ kind: 'HIDDEN', memberKey: 'user-1,user-2' }));
      memberRepo.find.mockResolvedValue([makeMember({ role: 'MEMBER' })]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.getGroupDetail('group-1', 'MEMBER', 'user-1');

      expect(result.kind).toBe('HIDDEN');
    });
```

- [ ] **Step 2: Chạy để thấy hỏng**

Run: `cd backend && npx jest src/modules/groups/groups.service.spec.ts -t "trả kind"`
Expected: FAIL. TypeScript báo `kind` không có trong `Partial<GroupEntity>`, hoặc `result.kind` là `undefined`.

- [ ] **Step 3: Migration**

Tạo `backend/src/database/migrations/1757700063000-AddHiddenGroups.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhóm ẩn cho nợ ngoài nhóm (spec 2026-11-18-nhom-an-no-ca-nhan-design.md): mỗi tập người là một nhóm
 * `kind = 'HIDDEN'`, khoá bằng `member_key` (user_id sắp tăng, nối dấu phẩy) để một tập người chỉ có
 * đúng một nhóm ẩn kể cả khi hai request chạy song song. Nhóm sẵn có giữ `GROUP`.
 */
export class AddHiddenGroups1757700063000 implements MigrationInterface {
  name = 'AddHiddenGroups1757700063000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "groups"
        ADD COLUMN "kind" varchar(10) NOT NULL DEFAULT 'GROUP',
        ADD COLUMN "member_key" text,
        ADD CONSTRAINT "CHK_groups_kind" CHECK ("kind" IN ('GROUP', 'HIDDEN')),
        ADD CONSTRAINT "CHK_groups_hidden_key" CHECK (("kind" = 'HIDDEN') = ("member_key" IS NOT NULL))
    `);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_groups_hidden_member_key" ON "groups" ("member_key") WHERE "kind" = 'HIDDEN'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "UQ_groups_hidden_member_key"`);
    await queryRunner.query(`
      ALTER TABLE "groups"
        DROP CONSTRAINT "CHK_groups_hidden_key",
        DROP CONSTRAINT "CHK_groups_kind",
        DROP COLUMN "member_key",
        DROP COLUMN "kind"
    `);
  }
}
```

`data-source.ts` nạp migration theo glob `src/database/migrations/*.ts`, nên không cần đăng ký thêm.

- [ ] **Step 4: Entity, interface, DTO, service**

`group.entity.ts`: thêm sau cột `currencyCode`:

```ts
  /** GROUP = nhóm thường; HIDDEN = nhóm ẩn của tab "Sổ nợ" (không có chủ nhóm, không hiện trong danh sách nhóm). */
  @Column({ type: 'varchar', length: 10, default: 'GROUP' })
  kind: 'GROUP' | 'HIDDEN';

  /** Chỉ nhóm ẩn: user_id các thành viên sắp tăng, nối dấu phẩy — khoá duy nhất của nhóm ẩn. */
  @Column({ name: 'member_key', type: 'text', nullable: true })
  memberKey: string | null;
```

`group.interface.ts`: trong `export interface GroupDetail extends GroupSummary {`, thêm dòng đầu:

```ts
  kind: 'GROUP' | 'HIDDEN';
```

`group-response.dto.ts`: trong `export class GroupDetailResponseDto extends GroupSummaryResponseDto {`, thêm trước `members`:

```ts
  @ApiProperty({ enum: ['GROUP', 'HIDDEN'], description: 'HIDDEN = nhóm ẩn của tab "Sổ nợ": ẩn mọi thao tác quản trị' })
  kind: 'GROUP' | 'HIDDEN';
```

`groups.service.ts`, dòng cuối của `getGroupDetail`:

```ts
    return { ...this.toSummary(group, myRole, settings), kind: group.kind, labels, members };
```

- [ ] **Step 5: Chạy test**

Run: `cd backend && npx jest src/modules/groups`
Expected: PASS toàn bộ. Các test cũ dùng `toEqual` vẫn qua, vì `makeGroup()` không đặt `kind` và `toEqual` bỏ qua thuộc tính `undefined`.

Run: `cd backend && npx tsc --noEmit -p tsconfig.json`
Expected: không lỗi.

- [ ] **Step 6: Commit (hỏi người dùng trước)**

```bash
git add backend/src/database/migrations/1757700063000-AddHiddenGroups.ts backend/src/modules/groups
git commit -m "feat(groups): thêm kind/member_key cho nhóm ẩn và trả kind trong chi tiết nhóm"
```

---

### Task 2: Ẩn nhóm ẩn khỏi danh sách nhóm, chặn rời nhóm ẩn

**Files:**
- Modify: `backend/src/modules/groups/groups.service.ts:66` (`listMyGroups`)
- Modify: `backend/src/modules/groups/constants/group-error-code.constant.ts`
- Modify: `backend/src/modules/groups/ownership/ownership.service.ts` (`leaveGroup`)
- Test: `backend/src/modules/groups/groups.service.spec.ts`, `backend/src/modules/groups/ownership/ownership.service.spec.ts`

**Interfaces:**
- Consumes: `GroupEntity.kind` (Task 1).
- Produces: `GroupErrorCode.GROUP_HIDDEN = 'GROUP_HIDDEN'`.

- [ ] **Step 1: Viết test hỏng (danh sách nhóm)**

Thêm vào khối `describe('listMyGroups'` của `groups.service.spec.ts`:

```ts
    it('chỉ hỏi nhóm thường — nhóm ẩn của tab Sổ nợ không hiện trong danh sách nhóm', async () => {
      memberRepo.find.mockResolvedValue([makeMember({ groupId: 'group-1', role: 'MEMBER' })]);
      groupRepo.findBy.mockResolvedValue([]);

      const result = await service.listMyGroups('user-1');

      expect(groupRepo.findBy).toHaveBeenCalledWith({ id: expect.anything(), kind: 'GROUP' });
      expect(result).toEqual([]);
    });
```

- [ ] **Step 2: Viết test hỏng (rời nhóm)**

Trong `ownership.service.spec.ts`:
- Đổi kiểu mock thành `jest.Mocked<Pick<GroupsService, 'getGroupDetail' | 'archiveGroup' | 'findGroupOrThrow'>>`.
- Trong `beforeEach`, khởi tạo:

```ts
    groupsService = {
      getGroupDetail: jest.fn(),
      archiveGroup: jest.fn(),
      findGroupOrThrow: jest.fn().mockResolvedValue({ id: 'group-1', kind: 'GROUP' })
    };
```

Thêm vào đầu khối `describe('leaveGroup'`:

```ts
    it('từ chối rời nhóm ẩn: rời sẽ phá khoá member_key của sổ nợ', async () => {
      groupsService.findGroupOrThrow.mockResolvedValue({ id: 'group-1', kind: 'HIDDEN' } as never);

      await expect(service.leaveGroup('group-1', makeMember({ role: 'MEMBER' }))).rejects.toMatchObject({
        errorCode: 'GROUP_HIDDEN'
      });
      expect(memberRepo.save).not.toHaveBeenCalled();
    });
```

- [ ] **Step 3: Chạy để thấy hỏng**

Run: `cd backend && npx jest src/modules/groups -t "nhóm ẩn"`
Expected: FAIL cả 2 ca. `findBy` được gọi không có `kind`, còn `leaveGroup` vẫn lưu `leftAt`.

- [ ] **Step 4: Cài đặt**

`group-error-code.constant.ts`, thêm khóa:

```ts
  GROUP_HIDDEN: 'GROUP_HIDDEN',
```

`groups.service.ts` trong `listMyGroups`, đổi dòng `const groups = await this.groupRepo.findBy({ id: In(groupIds) });` thành:

```ts
    // Nhóm ẩn (tab "Sổ nợ") có màn riêng; vòng dưới bỏ qua nhóm không có trong `groupsById`.
    const groups = await this.groupRepo.findBy({ id: In(groupIds), kind: 'GROUP' });
```

`ownership.service.ts`:
- Thêm import: `import { HttpStatus } from '@nestjs/common';` (gộp vào import `@nestjs/common` sẵn có) và `import { GroupErrorCode } from '../constants/group-error-code.constant';`.
- Thêm dòng đầu thân `leaveGroup`:

```ts
    const group = await this.groupsService.findGroupOrThrow(groupId);
    if (group.kind === 'HIDDEN') {
      throw new BusinessException(GroupErrorCode.GROUP_HIDDEN, 'Không thể rời sổ nợ riêng', HttpStatus.CONFLICT);
    }
```

- [ ] **Step 5: Chạy test**

Run: `cd backend && npx jest src/modules/groups`
Expected: PASS toàn bộ (các ca `leaveGroup` cũ qua nhờ mock mặc định trả `kind: 'GROUP'`).

- [ ] **Step 6: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/groups
git commit -m "feat(groups): ẩn nhóm ẩn khỏi danh sách nhóm và chặn rời nhóm ẩn"
```

---

### Task 3: Hàm thuần — khóa, tên và cộng nợ theo bạn

**Files:**
- Create: `backend/src/modules/hidden-groups/hidden-groups.logic.ts`
- Test: `backend/src/modules/hidden-groups/hidden-groups.logic.spec.ts`

**Interfaces:**
- Produces (Task 4 dùng):

```ts
export function hiddenMemberKey(userIds: string[]): string;
export function hiddenGroupName(names: string[]): string;
export interface HiddenGroupRow { groupId: string; groupName: string; myMemberId: string }
export interface MemberRow { id: string; groupId: string; userId: string }
export interface HiddenGroupRef { id: string; name: string; memberCount: number }
export interface FriendDebtTotal { friendId: string; netAmount: string; groups: HiddenGroupRef[] }
export function aggregateFriendDebts(
  myUserId: string,
  groups: HiddenGroupRow[],
  members: MemberRow[],
  suggestionsByGroup: Map<string, SettlementSuggestion[]>
): FriendDebtTotal[];
```

- [ ] **Step 1: Viết test hỏng**

`hidden-groups.logic.spec.ts`:

```ts
import { aggregateFriendDebts, hiddenGroupName, hiddenMemberKey, HiddenGroupRow, MemberRow } from './hidden-groups.logic';

describe('hiddenMemberKey', () => {
  it('không phụ thuộc thứ tự truyền vào', () => {
    expect(hiddenMemberKey(['c', 'a', 'b'])).toBe('a,b,c');
    expect(hiddenMemberKey(['b', 'c', 'a'])).toBe('a,b,c');
  });
});

describe('hiddenGroupName', () => {
  it('nối tên bằng ", " và cắt ở 150 ký tự', () => {
    expect(hiddenGroupName(['An', 'Bình'])).toBe('An, Bình');
    expect(hiddenGroupName(['x'.repeat(100), 'y'.repeat(100)])).toHaveLength(150);
  });
});

describe('aggregateFriendDebts', () => {
  const ME = 'u-me';
  const pair: HiddenGroupRow = { groupId: 'g-pair', groupName: 'Tôi, X', myMemberId: 'm-me-1' };
  const trio: HiddenGroupRow = { groupId: 'g-trio', groupName: 'Tôi, X, Y', myMemberId: 'm-me-2' };
  const members: MemberRow[] = [
    { id: 'm-me-1', groupId: 'g-pair', userId: ME },
    { id: 'm-x-1', groupId: 'g-pair', userId: 'u-x' },
    { id: 'm-me-2', groupId: 'g-trio', userId: ME },
    { id: 'm-x-2', groupId: 'g-trio', userId: 'u-x' },
    { id: 'm-y-2', groupId: 'g-trio', userId: 'u-y' }
  ];

  it('cộng dòng "bạn trả tôi", trừ dòng "tôi trả bạn", gộp qua mọi nhóm ẩn', () => {
    const result = aggregateFriendDebts(
      ME,
      [pair, trio],
      members,
      new Map([
        ['g-pair', [{ fromMemberId: 'm-x-1', toMemberId: 'm-me-1', amount: '200' }]],
        [
          'g-trio',
          [
            { fromMemberId: 'm-me-2', toMemberId: 'm-x-2', amount: '50' },
            { fromMemberId: 'm-y-2', toMemberId: 'm-me-2', amount: '30' }
          ]
        ]
      ])
    );

    expect(result).toEqual([
      {
        friendId: 'u-x',
        netAmount: '150',
        groups: [
          { id: 'g-pair', name: 'Tôi, X', memberCount: 2 },
          { id: 'g-trio', name: 'Tôi, X, Y', memberCount: 3 }
        ]
      },
      { friendId: 'u-y', netAmount: '30', groups: [{ id: 'g-trio', name: 'Tôi, X, Y', memberCount: 3 }] }
    ]);
  });

  it('dòng gợi ý giữa hai người khác không tính cho tôi; bạn đã cân bằng vẫn có dòng, xếp sau', () => {
    const result = aggregateFriendDebts(
      ME,
      [trio],
      members,
      new Map([['g-trio', [{ fromMemberId: 'm-y-2', toMemberId: 'm-x-2', amount: '999' }]]])
    );

    expect(result.map((r) => [r.friendId, r.netAmount])).toEqual([
      ['u-x', '0'],
      ['u-y', '0']
    ]);
  });

  it('số nợ lớn hơn (theo trị tuyệt đối) xếp trước, kể cả số âm', () => {
    const result = aggregateFriendDebts(
      ME,
      [trio],
      members,
      new Map([
        [
          'g-trio',
          [
            { fromMemberId: 'm-me-2', toMemberId: 'm-x-2', amount: '500' },
            { fromMemberId: 'm-y-2', toMemberId: 'm-me-2', amount: '100' }
          ]
        ]
      ])
    );

    expect(result.map((r) => [r.friendId, r.netAmount])).toEqual([
      ['u-x', '-500'],
      ['u-y', '100']
    ]);
  });
});
```

- [ ] **Step 2: Chạy để thấy hỏng**

Run: `cd backend && npx jest src/modules/hidden-groups/hidden-groups.logic.spec.ts`
Expected: FAIL, "Cannot find module './hidden-groups.logic'".

- [ ] **Step 3: Cài đặt**

`hidden-groups.logic.ts`:

```ts
import { formatMoney, parseMoney, SettlementSuggestion } from 'src/common/money';

/** Khoá duy nhất của nhóm ẩn: user_id sắp tăng, nối dấu phẩy — cùng tập người thì cùng khoá. */
export function hiddenMemberKey(userIds: string[]): string {
  return [...userIds].sort().join(',');
}

/** Tên nhóm ẩn = tên các thành viên, để mọi chỗ đang chèn `group.name` (thông báo, "Bạn cần trả") đọc được. */
export function hiddenGroupName(names: string[]): string {
  return names.join(', ').slice(0, 150);
}

export interface HiddenGroupRow {
  groupId: string;
  groupName: string;
  myMemberId: string;
}

export interface MemberRow {
  id: string;
  groupId: string;
  userId: string;
}

export interface HiddenGroupRef {
  id: string;
  name: string;
  memberCount: number;
}

export interface FriendDebtTotal {
  friendId: string;
  /** Dương: bạn nợ mình; âm: mình nợ bạn; "0": cân bằng. */
  netAmount: string;
  groups: HiddenGroupRef[];
}

/**
 * Số nợ ròng với từng người bạn qua các nhóm ẩn, tính từ GỢI Ý THANH TOÁN của từng nhóm (không phải từ từng
 * khoản chi) — để khớp màn kế hoạch thanh toán và về 0 khi đã trả xong. Mỗi người cùng nhóm ẩn đều có dòng,
 * kể cả khi cân bằng; khác 0 xếp trước, số lớn (trị tuyệt đối) trước.
 */
export function aggregateFriendDebts(
  myUserId: string,
  groups: HiddenGroupRow[],
  members: MemberRow[],
  suggestionsByGroup: Map<string, SettlementSuggestion[]>
): FriendDebtTotal[] {
  const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
  const memberCount = new Map<string, number>();
  for (const m of members) memberCount.set(m.groupId, (memberCount.get(m.groupId) ?? 0) + 1);

  const byFriend = new Map<string, { net: bigint; groups: HiddenGroupRef[] }>();
  const entry = (friendId: string) => {
    let e = byFriend.get(friendId);
    if (!e) byFriend.set(friendId, (e = { net: 0n, groups: [] }));
    return e;
  };

  for (const g of groups) {
    const ref: HiddenGroupRef = { id: g.groupId, name: g.groupName, memberCount: memberCount.get(g.groupId) ?? 0 };
    for (const m of members) {
      if (m.groupId === g.groupId && m.userId !== myUserId) entry(m.userId).groups.push(ref);
    }
    for (const s of suggestionsByGroup.get(g.groupId) ?? []) {
      const amount = parseMoney(s.amount);
      if (s.toMemberId === g.myMemberId) {
        const friendId = userOfMember.get(s.fromMemberId);
        if (friendId) entry(friendId).net += amount;
      } else if (s.fromMemberId === g.myMemberId) {
        const friendId = userOfMember.get(s.toMemberId);
        if (friendId) entry(friendId).net -= amount;
      }
    }
  }

  const abs = (v: bigint) => (v < 0n ? -v : v);
  return [...byFriend.entries()]
    .sort(([idA, a], [idB, b]) => {
      const diff = abs(b.net) - abs(a.net);
      if (diff !== 0n) return diff > 0n ? 1 : -1;
      return idA < idB ? -1 : idA > idB ? 1 : 0;
    })
    .map(([friendId, e]) => ({
      friendId,
      netAmount: formatMoney(e.net),
      groups: [...e.groups].sort((a, b) => a.memberCount - b.memberCount || a.name.localeCompare(b.name))
    }));
}
```

- [ ] **Step 4: Chạy test**

Run: `cd backend && npx jest src/modules/hidden-groups/hidden-groups.logic.spec.ts`
Expected: PASS 5 ca.

- [ ] **Step 5: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/hidden-groups/hidden-groups.logic.ts backend/src/modules/hidden-groups/hidden-groups.logic.spec.ts
git commit -m "feat(hidden-groups): hàm thuần khoá nhóm ẩn và cộng nợ theo bạn từ gợi ý thanh toán"
```

---

### Task 4: `HiddenGroupsModule` — service, controller, test tích hợp

**Files:**
- Create: `backend/src/modules/hidden-groups/dto/hidden-groups.dto.ts`
- Create: `backend/src/modules/hidden-groups/hidden-groups.service.ts`
- Create: `backend/src/modules/hidden-groups/hidden-groups.controller.ts`
- Create: `backend/src/modules/hidden-groups/hidden-groups.module.ts`
- Modify: `backend/src/app.module.ts` (thêm `HiddenGroupsModule` vào `imports`)
- Modify: `backend/src/test-support/integration-module.ts` (thêm `GroupSettingsEntity`, `FriendRequestEntity` vào `ENTITIES`)
- Test: `backend/src/modules/hidden-groups/hidden-groups.integration.spec.ts`

**Interfaces:**
- Consumes: các hàm và kiểu của Task 3; `FriendshipsService.areFriends(a, b): Promise<boolean>`; `BalancesService.getSettlementSuggestions(groupId): Promise<{ suggestions: SettlementSuggestion[] }>`; `UsersService.findByIds(ids): Promise<UserSummary[]>`.
- Produces:
  - `HiddenGroupsService.openHiddenGroup(userId: string, memberUserIds: string[]): Promise<{ groupId: string }>`
  - `HiddenGroupsService.listDebts(userId: string): Promise<FriendDebtResponseDto[]>`
  - **HTTP:** `POST /hidden-groups` với body `{ memberUserIds: string[] }`, trả 200 kèm `{ groupId }`. `GET /hidden-groups/debts` trả `[{ friendId, displayName, avatarUrl, netAmount, groups: [{ id, name, memberCount }] }]`. Cả hai được interceptor sẵn có bọc trong `{ data: … }`.

- [ ] **Step 1: Hỏi người dùng có cho chạy test tích hợp không**

Hỏi trước khi chạy: lệnh này **áp migration `AddHiddenGroups` lên DB Neon `split_mate`** trong `backend/.env`. Nếu người dùng không đồng ý, chạy trên Docker bằng `npm run test:db:up` và tạm bỏ `DATABASE_URL` cho lệnh test.

- [ ] **Step 2: Thêm entity vào integration module**

`integration-module.ts`:
- Thêm import:
  - `import { GroupSettingsEntity } from 'src/modules/groups/entities/group-settings.entity';`
  - `import { FriendRequestEntity } from 'src/modules/friendships/entities/friend-request.entity';`
- Thêm `GroupSettingsEntity,` và `FriendRequestEntity,` vào mảng `ENTITIES`, ngay sau `FriendshipEntity,`.

- [ ] **Step 3: Viết test tích hợp hỏng**

`hidden-groups.integration.spec.ts`:

```ts
import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from 'src/modules/friendships/interfaces/friend-notification-dispatcher.interface';
import { createIntegrationModule, purgeSeeded, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { HiddenGroupsService } from './hidden-groups.service';

describe('HiddenGroupsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: HiddenGroupsService;
  let expenses: ExpensesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [HiddenGroupsService, FriendshipsService, { provide: FRIEND_NOTIFICATION_DISPATCHER, useValue: {} }]
    });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(HiddenGroupsService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  // DB test dùng chung: dọn cả nhóm ẩn do service tạo, group_settings và friendships (purgeSeeded không biết hai bảng này).
  afterEach(async () => {
    const created = await ds.query<{ id: string }[]>(
      `SELECT DISTINCT group_id AS id FROM group_members WHERE user_id = ANY($1::uuid[])`,
      [seeded.userIds]
    );
    for (const { id } of created) if (!seeded.groupIds.includes(id)) seeded.groupIds.push(id);
    await ds.query(`DELETE FROM settlements WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    await ds.query(`DELETE FROM group_settings WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    await ds.query(
      `DELETE FROM friendships WHERE user_low_id = ANY($1::uuid[]) OR user_high_id = ANY($1::uuid[])`,
      [seeded.userIds]
    );
    await purgeSeeded(ds, seeded);
    seeded.groupIds.length = 0;
    seeded.userIds.length = 0;
  });

  async function users(count: number): Promise<string[]> {
    const result = await seedGroup(ds, count);
    seeded.groupIds.push(result.groupId);
    seeded.userIds.push(...result.userIds);
    return result.userIds;
  }

  async function befriend(a: string, b: string): Promise<void> {
    const [low, high] = a < b ? [a, b] : [b, a];
    await ds.query(`INSERT INTO friendships (user_low_id, user_high_id, friend_date) VALUES ($1, $2, now())`, [low, high]);
  }

  async function memberId(groupId: string, userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `SELECT id FROM group_members WHERE group_id = $1 AND user_id = $2`,
      [groupId, userId]
    );
    return row.id;
  }

  it('cùng tập người, khác thứ tự, gọi song song: đúng một nhóm HIDDEN, mọi người là MEMBER', async () => {
    const [me, x, y] = await users(3);
    await befriend(me, x);
    await befriend(me, y);

    const [a, b] = await Promise.all([service.openHiddenGroup(me, [x, y]), service.openHiddenGroup(me, [y, x])]);

    expect(a.groupId).toBe(b.groupId);
    const [group] = await ds.query<{ kind: string; member_key: string }[]>(
      `SELECT kind, member_key FROM groups WHERE id = $1`,
      [a.groupId]
    );
    expect(group).toEqual({ kind: 'HIDDEN', member_key: [me, x, y].sort().join(',') });
    const roles = await ds.query<{ role: string }[]>(`SELECT role FROM group_members WHERE group_id = $1`, [a.groupId]);
    expect(roles.map((r) => r.role)).toEqual(['MEMBER', 'MEMBER', 'MEMBER']);
    const [settings] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM group_settings WHERE group_id = $1`, [
      a.groupId
    ]);
    expect(settings.n).toBe('1');
  });

  it('từ chối người không phải bạn, và từ chối khi danh sách có chính mình', async () => {
    const [me, x, stranger] = await users(3);
    await befriend(me, x);

    await expect(service.openHiddenGroup(me, [x, stranger])).rejects.toBeInstanceOf(ForbiddenException);
    await expect(service.openHiddenGroup(me, [me, x])).rejects.toBeInstanceOf(BadRequestException);
    const [count] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM groups WHERE member_key = $1`, [
      [me, x, stranger].sort().join(',')
    ]);
    expect(count.n).toBe('0');
  });

  it('listDebts: X nợ tôi 100 thì hai phía thấy ±100; X trả xong thì về 0 mà vẫn còn dòng', async () => {
    const [me, x] = await users(2);
    await befriend(me, x);
    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meMember, xMember] = [await memberId(groupId, me), await memberId(groupId, x)];
    await seedExpense(expenses, {
      groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [xMember],
      amount: '100'
    });

    expect(await service.listDebts(me)).toEqual([
      expect.objectContaining({ friendId: x, netAmount: '100', groups: [expect.objectContaining({ id: groupId })] })
    ]);
    expect(await service.listDebts(x)).toEqual([expect.objectContaining({ friendId: me, netAmount: '-100' })]);

    await ds.query(
      `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
       VALUES ($1, $2, $3, '100', 'MANUAL', 'COMPLETED', $2)`,
      [groupId, xMember, meMember]
    );
    expect(await service.listDebts(me)).toEqual([expect.objectContaining({ friendId: x, netAmount: '0' })]);
  });
});
```

- [ ] **Step 4: Chạy để thấy hỏng**

Run: `cd backend && npm run test:integration -- hidden-groups`
Expected: FAIL, "Cannot find module './hidden-groups.service'".

- [ ] **Step 5: DTO**

`dto/hidden-groups.dto.ts`:

```ts
import { ApiProperty } from '@nestjs/swagger';
import { ArrayMaxSize, ArrayMinSize, ArrayUnique, IsArray, IsUUID } from 'class-validator';

export class OpenHiddenGroupDto {
  @ApiProperty({ type: [String], description: 'user_id các bạn cùng ghi khoản (1–20 người, không gồm chính mình)' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(20)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  memberUserIds: string[];
}

export class OpenHiddenGroupResponseDto {
  @ApiProperty()
  groupId: string;
}

export class HiddenGroupRefDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ description: 'Tên các thành viên lúc tạo' })
  name: string;

  @ApiProperty()
  memberCount: number;
}

export class FriendDebtResponseDto {
  @ApiProperty()
  friendId: string;

  @ApiProperty()
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'MoneyString có dấu. Dương: bạn nợ mình; âm: mình nợ bạn; "0": cân bằng', example: '150000' })
  netAmount: string;

  @ApiProperty({ type: [HiddenGroupRefDto] })
  groups: HiddenGroupRefDto[];
}
```

- [ ] **Step 6: Service**

`hidden-groups.service.ts`:

```ts
import { BadRequestException, ForbiddenException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { SettlementSuggestion } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupSettingsEntity } from 'src/modules/groups/entities/group-settings.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { UsersService } from 'src/modules/users/users.service';
import { FriendDebtResponseDto } from './dto/hidden-groups.dto';
import { aggregateFriendDebts, HiddenGroupRow, hiddenGroupName, hiddenMemberKey } from './hidden-groups.logic';

/** Nhóm ẩn của tab "Sổ nợ" (spec 2026-11-18-nhom-an-no-ca-nhan-design.md). */
@Injectable()
export class HiddenGroupsService {
  constructor(
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(GroupSettingsEntity) private readonly settingsRepo: Repository<GroupSettingsEntity>,
    private readonly friendships: FriendshipsService,
    private readonly balances: BalancesService,
    private readonly users: UsersService
  ) {}

  /**
   * Tìm hoặc tạo nhóm ẩn cho {người gọi} ∪ memberUserIds. Idempotent: cùng tập người (thứ tự nào cũng được)
   * trả cùng một nhóm; hai request song song đụng `UQ_groups_hidden_member_key` thì bên thua đọc lại nhóm
   * của bên thắng. Mọi thành viên là MEMBER — không ai là chủ nhóm, nên route quản trị tự từ chối.
   */
  @Transactional()
  async openHiddenGroup(userId: string, memberUserIds: string[]): Promise<{ groupId: string }> {
    if (memberUserIds.includes(userId)) {
      throw new BadRequestException('Không cần chọn chính mình');
    }
    for (const other of memberUserIds) {
      if (!(await this.friendships.areFriends(userId, other))) {
        throw new ForbiddenException('Chỉ ghi nợ được với bạn bè');
      }
    }

    const memberKey = hiddenMemberKey([userId, ...memberUserIds]);
    const existing = await this.groupRepo.findOne({ where: { kind: 'HIDDEN', memberKey } });
    if (existing) return { groupId: existing.id };

    const allUserIds = memberKey.split(',');
    const names = new Map((await this.users.findByIds(allUserIds)).map((u) => [u.id, u.displayName]));
    const inserted = await this.groupRepo
      .createQueryBuilder()
      .insert()
      .values({
        name: hiddenGroupName(allUserIds.map((id) => names.get(id) ?? 'Thành viên')),
        createdBy: userId,
        kind: 'HIDDEN',
        memberKey
      })
      .orIgnore()
      .returning('id')
      .execute();
    const groupId = (inserted.raw as { id: string }[])[0]?.id;
    if (!groupId) {
      const winner = await this.groupRepo.findOneOrFail({ where: { kind: 'HIDDEN', memberKey } });
      return { groupId: winner.id };
    }

    await this.memberRepo.insert(allUserIds.map((id) => ({ groupId, userId: id, role: GroupMemberRole.MEMBER })));
    await this.settingsRepo.insert({ groupId });
    return { groupId };
  }

  /** Số nợ ròng với từng người bạn qua các nhóm ẩn mình đang ở — xem `aggregateFriendDebts`. */
  async listDebts(userId: string): Promise<FriendDebtResponseDto[]> {
    const groups = await this.memberRepo.query<HiddenGroupRow[]>(
      `SELECT gm.group_id AS "groupId", g.name AS "groupName", gm.id AS "myMemberId"
         FROM group_members gm
         JOIN groups g ON g.id = gm.group_id
        WHERE gm.user_id = $1 AND gm.left_at IS NULL AND g.kind = 'HIDDEN'`,
      [userId]
    );
    if (groups.length === 0) return [];

    const groupIds = groups.map((g) => g.groupId);
    const members = await this.memberRepo.find({ where: { groupId: In(groupIds), leftAt: IsNull() } });
    // ponytail: một truy vấn số dư cho mỗi nhóm ẩn (giống listMyPayables); gộp thành một câu GROUP BY khi một
    // người ở hàng trăm nhóm ẩn.
    const suggestions = await Promise.all(groupIds.map((id) => this.balances.getSettlementSuggestions(id)));
    const suggestionsByGroup = new Map<string, SettlementSuggestion[]>(
      groupIds.map((id, i) => [id, suggestions[i].suggestions])
    );

    const totals = aggregateFriendDebts(userId, groups, members, suggestionsByGroup);
    const profiles = new Map((await this.users.findByIds(totals.map((t) => t.friendId))).map((u) => [u.id, u]));
    return totals.map((t) => ({
      ...t,
      displayName: profiles.get(t.friendId)?.displayName ?? 'Thành viên',
      avatarUrl: profiles.get(t.friendId)?.avatarUrl ?? null
    }));
  }
}
```

- [ ] **Step 7: Controller và module**

`hidden-groups.controller.ts`:

```ts
import { Body, Controller, Get, HttpCode, HttpStatus, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { FriendDebtResponseDto, OpenHiddenGroupDto, OpenHiddenGroupResponseDto } from './dto/hidden-groups.dto';
import { HiddenGroupsService } from './hidden-groups.service';

@ApiTags('hidden-groups')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('hidden-groups')
export class HiddenGroupsController {
  constructor(private readonly hiddenGroups: HiddenGroupsService) {}

  @Post()
  @HttpCode(HttpStatus.OK)
  @SwaggerDoc({
    summary: 'Tìm hoặc tạo nhóm ẩn (tab Sổ nợ) cho mình và các bạn được chọn',
    description: 'Idempotent theo tập người. Sau đó ghi khoản qua POST /groups/:id/expenses như nhóm thường.',
    bodyType: OpenHiddenGroupDto,
    responseType: OpenHiddenGroupResponseDto
  })
  open(@CurrentUser() user: UserEntity, @Body() dto: OpenHiddenGroupDto): Promise<{ groupId: string }> {
    return this.hiddenGroups.openHiddenGroup(user.id, dto.memberUserIds);
  }

  @Get('debts')
  @SwaggerDoc({
    summary: 'Số nợ ròng với từng người bạn qua các nhóm ẩn',
    description: 'Tính từ gợi ý thanh toán của từng nhóm ẩn. Người đã cân bằng vẫn có dòng (netAmount "0").',
    responseType: FriendDebtResponseDto,
    isArray: true
  })
  listDebts(@CurrentUser() user: UserEntity): Promise<FriendDebtResponseDto[]> {
    return this.hiddenGroups.listDebts(user.id);
  }
}
```

`hidden-groups.module.ts`:

```ts
import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BalancesModule } from '../balances/balances.module';
import { FriendshipsModule } from '../friendships/friendships.module';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupSettingsEntity } from '../groups/entities/group-settings.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { UsersModule } from '../users/users.module';
import { HiddenGroupsController } from './hidden-groups.controller';
import { HiddenGroupsService } from './hidden-groups.service';

/** Module riêng (không nằm trong GroupsModule) vì cần BalancesModule, mà BalancesModule đã import GroupsModule. */
@Module({
  imports: [
    TypeOrmModule.forFeature([GroupEntity, GroupMemberEntity, GroupSettingsEntity]),
    BalancesModule,
    FriendshipsModule,
    UsersModule
  ],
  controllers: [HiddenGroupsController],
  providers: [HiddenGroupsService]
})
export class HiddenGroupsModule {}
```

`app.module.ts`:
- Thêm import: `import { HiddenGroupsModule } from './modules/hidden-groups/hidden-groups.module';`
- Thêm `HiddenGroupsModule,` vào mảng `imports`, ngay sau `OwnershipModule,`.

- [ ] **Step 8: Chạy test**

Run: `cd backend && npm run test:integration -- hidden-groups`
Expected: PASS 3 ca.

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx jest src/modules/hidden-groups src/modules/groups`
Expected: không lỗi kiểu; mọi unit test PASS.

- [ ] **Step 9: Khởi động thử để bắt lỗi DI**

Run: `cd backend && npm run build && timeout 20 node dist/main.js` (cần `.env` hợp lệ)
Expected: log `Nest application successfully started`, không có `Nest can't resolve dependencies of HiddenGroupsService`. Tắt sau khi thấy dòng đó.

- [ ] **Step 10: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/hidden-groups backend/src/app.module.ts backend/src/test-support/integration-module.ts
git commit -m "feat(hidden-groups): API mở nhóm ẩn và tổng nợ theo bạn cho tab Sổ nợ"
```

---

### Task 5: Mobile — `GroupDetail.kind` và `DebtBookService`

**Files:**
- Modify: `mobile/lib/features/groups/data/groups_service.dart` (class `GroupDetail`)
- Create: `mobile/lib/features/debt_book/data/debt_book_service.dart`
- Test: `mobile/test/features/debt_book/debt_book_service_test.dart`

**Interfaces:**
- Produces:
  - `GroupDetail.kind` (String) và `GroupDetail.isHidden` (bool).
  - `class FriendDebt { friendId, displayName, avatarUrl, netAmount, groups }`, có getter `int get sign`.
  - `class HiddenGroupRef { id, name, memberCount }`.
  - `DebtBookService.listDebts(): Future<List<FriendDebt>>` và `DebtBookService.openHiddenGroup(List<String> friendIds): Future<String>`.
  - Provider: `debtBookServiceProvider`, `friendDebtsProvider` (`FutureProvider.autoDispose<List<FriendDebt>>`).

- [ ] **Step 1: Viết test hỏng**

`mobile/test/features/debt_book/debt_book_service_test.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';

Dio _dio(List<RequestOptions> seen, Object Function(RequestOptions) reply) =>
    Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        seen.add(options);
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: reply(options)));
      }));

void main() {
  test('listDebts đọc đúng số nợ (chuỗi, không mất chữ số) và các nhóm ẩn', () async {
    final seen = <RequestOptions>[];
    final service = DebtBookService(
      dio: _dio(seen, (_) => {
            'data': [
              {
                'friendId': 'u1',
                'displayName': 'An',
                'avatarUrl': null,
                'netAmount': '-12345678901234567890',
                'groups': [
                  {'id': 'g1', 'name': 'Tôi, An', 'memberCount': 2},
                ],
              },
            ],
          }),
    );

    final debts = await service.listDebts();

    expect(seen.single.path, '/hidden-groups/debts');
    expect(debts.single.netAmount, '-12345678901234567890');
    expect(debts.single.sign, -1);
    expect(debts.single.groups.single.memberCount, 2);
  });

  test('openHiddenGroup gửi danh sách bạn và trả groupId', () async {
    final seen = <RequestOptions>[];
    final service = DebtBookService(dio: _dio(seen, (_) => {'data': {'groupId': 'g9'}}));

    final groupId = await service.openHiddenGroup(['u1', 'u2']);

    expect(seen.single.method, 'POST');
    expect(seen.single.path, '/hidden-groups');
    expect(seen.single.data, {'memberUserIds': ['u1', 'u2']});
    expect(groupId, 'g9');
  });

  test('GroupDetail đọc kind; dữ liệu cũ trong kho ngoại tuyến không có kind thì là GROUP', () {
    final base = {
      'id': 'g1',
      'name': 'N',
      'avatarUrl': null,
      'status': 'ACTIVE',
      'myRole': 'MEMBER',
      'joinApproval': 'REQUIRED',
      'members': <dynamic>[],
    };
    expect(GroupDetail.fromJson({...base, 'kind': 'HIDDEN'}).isHidden, isTrue);
    expect(GroupDetail.fromJson(base).isHidden, isFalse);
    expect(GroupDetail.fromJson(GroupDetail.fromJson({...base, 'kind': 'HIDDEN'}).toJson()).isHidden, isTrue);
  });
}
```

- [ ] **Step 2: Chạy để thấy hỏng**

Run: `cd mobile && flutter test -j 1 test/features/debt_book/debt_book_service_test.dart`
Expected: FAIL do lỗi biên dịch: chưa có `debt_book_service.dart` và `isHidden`.

- [ ] **Step 3: `GroupDetail.kind`**

Trong `groups_service.dart`, class `GroupDetail`:
- Constructor: thêm tham số `this.kind = 'GROUP',` sau `required this.members,`.
- Trường: thêm `final String kind;` sau `final List<GroupMember> members;`.
- Getter: thêm `bool get isHidden => kind == 'HIDDEN';` sau getter `requiresJoinApproval`.
- `copyWith`: thêm `kind: kind,` vào lời gọi `GroupDetail(`.
- `fromJson`: thêm `kind: json['kind'] as String? ?? 'GROUP',`.
- `toJson`: thêm `'kind': kind,`.

- [ ] **Step 4: `DebtBookService`**

`mobile/lib/features/debt_book/data/debt_book_service.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/offline/cache/network_status.dart';

/// Một nhóm ẩn (sổ nợ riêng với một tập bạn) — mở bằng màn chi tiết nhóm sẵn có.
class HiddenGroupRef {
  const HiddenGroupRef({required this.id, required this.name, required this.memberCount});

  final String id;
  final String name;
  final int memberCount;

  factory HiddenGroupRef.fromJson(Map<String, dynamic> json) => HiddenGroupRef(
        id: json['id'] as String,
        name: json['name'] as String,
        memberCount: json['memberCount'] as int,
      );
}

/// Số nợ ròng với một người bạn, gộp qua mọi nhóm ẩn có cả hai người.
class FriendDebt {
  const FriendDebt({
    required this.friendId,
    required this.displayName,
    required this.avatarUrl,
    required this.netAmount,
    required this.groups,
  });

  final String friendId;
  final String displayName;
  final String? avatarUrl;

  /// MoneyString có dấu. Dương: bạn nợ mình; âm: mình nợ bạn; '0': cân bằng. Giữ chuỗi để không mất chữ số.
  final String netAmount;
  final List<HiddenGroupRef> groups;

  int get sign => BigInt.parse(netAmount).sign;

  factory FriendDebt.fromJson(Map<String, dynamic> json) => FriendDebt(
        friendId: json['friendId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        netAmount: json['netAmount'] as String,
        groups: (json['groups'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(HiddenGroupRef.fromJson)
            .toList(),
      );
}

class DebtBookService {
  DebtBookService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<FriendDebt>> listDebts() async {
    final response = await _dio.get<Map<String, dynamic>>('/hidden-groups/debts');
    final data = response.data!['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(FriendDebt.fromJson).toList();
  }

  /// Tìm hoặc tạo nhóm ẩn cho mình và [friendIds]; trả groupId để mở màn thêm khoản chi.
  Future<String> openHiddenGroup(List<String> friendIds) async {
    final response = await _dio.post<Map<String, dynamic>>('/hidden-groups', data: {'memberUserIds': friendIds});
    return (response.data!['data'] as Map<String, dynamic>)['groupId'] as String;
  }
}

final debtBookServiceProvider = Provider<DebtBookService>((ref) => DebtBookService(dio: ref.watch(dioProvider)));

final friendDebtsProvider = FutureProvider.autoDispose<List<FriendDebt>>((ref) {
  ref.refetchOnReconnect();
  return ref.watch(debtBookServiceProvider).listDebts();
});
```

- [ ] **Step 5: Chạy test**

Run: `cd mobile && flutter test -j 1 test/features/debt_book/debt_book_service_test.dart && flutter analyze lib/features/debt_book lib/features/groups/data`
Expected: PASS 3 ca; `No issues found!`.

- [ ] **Step 6: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/debt_book/data mobile/lib/features/groups/data/groups_service.dart mobile/test/features/debt_book/debt_book_service_test.dart
git commit -m "feat(mobile): dịch vụ Sổ nợ và đọc kind của nhóm"
```

---

### Task 6: Mobile — màn "Sổ nợ" và bước chọn bạn

**Files:**
- Create: `mobile/lib/features/debt_book/presentation/pick_friends_sheet.dart`
- Create: `mobile/lib/features/debt_book/presentation/debt_book_screen.dart`
- Modify: `mobile/lib/core/router/app_router.dart` (chỉ thêm hằng `AppRoute.debtBook`; route làm ở Task 7)
- Test: `mobile/test/features/debt_book/debt_book_screen_test.dart`

**Interfaces:**
- Consumes: `friendDebtsProvider`, `debtBookServiceProvider` (Task 5); `friendsServiceProvider.getFriends()` sẵn có; `AppRoute.createExpense`.
- Produces:
  - `AppRoute.debtBook = '/debt-book'`.
  - `class DebtBookScreen extends ConsumerWidget`.
  - `Future<List<String>?> showPickFriendsSheet(BuildContext context)`.

- [ ] **Step 1: Viết test hỏng**

`mobile/test/features/debt_book/debt_book_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/debt_book/data/debt_book_service.dart';
import 'package:group_expense/features/debt_book/presentation/debt_book_screen.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';

import '../../support/screen_sizes.dart';

class _FakeDebtBook implements DebtBookService {
  _FakeDebtBook(this.debts);
  final List<FriendDebt> debts;
  final opened = <List<String>>[];

  @override
  Future<List<FriendDebt>> listDebts() async => debts;

  @override
  Future<String> openHiddenGroup(List<String> friendIds) async {
    opened.add(friendIds);
    return 'g-new';
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFriends implements FriendsService {
  @override
  Future<List<Friend>> getFriends() async => const [
        Friend(id: 'u1', displayName: 'An', avatarUrl: null),
        Friend(id: 'u2', displayName: 'Bình', avatarUrl: null),
      ];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FriendDebt _debt(String id, String name, String amount) => FriendDebt(
      friendId: id,
      displayName: name,
      avatarUrl: null,
      netAmount: amount,
      groups: [HiddenGroupRef(id: 'g-$id', name: 'Tôi, $name', memberCount: 2)],
    );

Future<_FakeDebtBook> _pump(WidgetTester tester, List<FriendDebt> debts) async {
  final fake = _FakeDebtBook(debts);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const DebtBookScreen()),
    GoRoute(
      path: AppRoute.createExpense,
      builder: (_, state) => Text('create:${state.uri.queryParameters['groupId']}'),
    ),
    GoRoute(path: '${AppRoute.debtBook}/:id', builder: (_, state) => Text('group:${state.pathParameters['id']}')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      debtBookServiceProvider.overrideWithValue(fake),
      friendsServiceProvider.overrideWithValue(_FakeFriends()),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('hiện hai chiều nợ và "Đã cân bằng"', (tester) async {
    await _pump(tester, [_debt('u1', 'An', '150000'), _debt('u2', 'Bình', '-50000'), _debt('u3', 'Chi', '0')]);

    expect(find.textContaining('An nợ bạn'), findsOneWidget);
    expect(find.textContaining('Bạn nợ Bình'), findsOneWidget);
    expect(find.text('Đã cân bằng'), findsOneWidget);
  });

  testWidgets('chưa có khoản nào: hiện hướng dẫn ghi khoản', (tester) async {
    await _pump(tester, []);

    expect(find.textContaining('Chưa ghi khoản nào'), findsOneWidget);
  });

  testWidgets('Ghi khoản → chọn bạn → Tiếp: mở nhóm ẩn rồi mở màn thêm khoản chi với groupId', (tester) async {
    final fake = await _pump(tester, []);

    await tester.tap(find.text('Ghi khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('An'));
    await tester.tap(find.text('Bình'));
    await tester.tap(find.text('Tiếp (2)'));
    await tester.pumpAndSettle();

    expect(fake.opened, [
      ['u1', 'u2'],
    ]);
    expect(find.text('create:g-new'), findsOneWidget);
  });

  testWidgets('chạm một người bạn rồi chọn sổ nợ: mở chi tiết nhóm ẩn', (tester) async {
    await _pump(tester, [_debt('u1', 'An', '150000')]);

    await tester.tap(find.text('An'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tôi, An'));
    await tester.pumpAndSettle();

    expect(find.text('group:g-u1'), findsOneWidget);
  });

  testWidgets('không tràn ở máy nhỏ', (tester) async {
    useScreen(tester, smallPhone);
    await _pump(tester, [_debt('u1', 'Nguyễn Văn Một Cái Tên Rất Dài', '123456789')]);
  });
}
```

- [ ] **Step 2: Chạy để thấy hỏng**

Run: `cd mobile && flutter test -j 1 test/features/debt_book/debt_book_screen_test.dart`
Expected: FAIL do lỗi biên dịch: chưa có `debt_book_screen.dart` và `AppRoute.debtBook`.

- [ ] **Step 3: Hằng route**

`app_router.dart`, trong `class AppRoute`, thêm:

```dart
  static const String debtBook = '/debt-book';
```

- [ ] **Step 4: Sheet chọn bạn**

`pick_friends_sheet.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/cache/expense_filter.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../friends/data/friends_service.dart';

/// Khớp giới hạn của POST /hidden-groups (1–20 người, không gồm chính mình).
const _maxFriends = 20;

final _pickableFriendsProvider = FutureProvider.autoDispose<List<Friend>>((ref) async {
  final friends = await ref.watch(friendsServiceProvider).getFriends();
  return [...friends]..sort((a, b) => foldVietnamese(a.displayName).compareTo(foldVietnamese(b.displayName)));
});

/// Chọn những người bạn cùng ghi khoản. Trả danh sách userId theo thứ tự chọn, hoặc null nếu đóng sheet.
Future<List<String>?> showPickFriendsSheet(BuildContext context) => showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _PickFriendsSheet(),
    );

class _PickFriendsSheet extends ConsumerStatefulWidget {
  const _PickFriendsSheet();

  @override
  ConsumerState<_PickFriendsSheet> createState() => _PickFriendsSheetState();
}

class _PickFriendsSheetState extends ConsumerState<_PickFriendsSheet> {
  final _picked = <String>[];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Ghi khoản với ai?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            Flexible(
              child: AsyncValueView<List<Friend>>(
                value: ref.watch(_pickableFriendsProvider),
                onRetry: () => ref.invalidate(_pickableFriendsProvider),
                empty: (friends) => friends.isEmpty,
                data: (friends) => ListView(
                  shrinkWrap: true,
                  children: [
                    for (final friend in friends)
                      CheckboxListTile(
                        value: _picked.contains(friend.id),
                        title: Text(friend.displayName, overflow: TextOverflow.ellipsis),
                        onChanged: !_picked.contains(friend.id) && _picked.length >= _maxFriends
                            ? null
                            : (checked) => setState(
                                  () => checked == true ? _picked.add(friend.id) : _picked.remove(friend.id),
                                ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _picked.isEmpty ? null : () => Navigator.of(context).pop(List.of(_picked)),
                  child: Text(_picked.isEmpty ? 'Chọn ít nhất một bạn' : 'Tiếp (${_picked.length})'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: Màn Sổ nợ**

`debt_book_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/tab_header.dart';
import '../data/debt_book_service.dart';
import 'pick_friends_sheet.dart';

/// Tab "Sổ nợ" (spec 2026-11-18-nhom-an-no-ca-nhan-design.md, Mục 6): nợ ngoài nhóm theo từng người bạn.
class DebtBookScreen extends ConsumerWidget {
  const DebtBookScreen({super.key});

  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final friendIds = await showPickFriendsSheet(context);
    if (friendIds == null || friendIds.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final groupId = await ref.read(debtBookServiceProvider).openHiddenGroup(friendIds);
      if (!context.mounted) return;
      await context.push('${AppRoute.createExpense}?groupId=$groupId');
      ref.invalidate(friendDebtsProvider);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final debts = ref.watch(friendDebtsProvider);

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _record(context, ref),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('Ghi khoản'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabHeader.text('Sổ nợ'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.refresh(friendDebtsProvider.future),
                child: debts.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => AppErrorView(failure: error, onRetry: () => ref.invalidate(friendDebtsProvider)),
                  data: (list) => list.isEmpty
                      ? ListView(children: const [_EmptyHint()])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: list.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _FriendDebtCard(debt: list[i]),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
        child: Text(
          'Chưa ghi khoản nào ngoài nhóm.\nBấm "Ghi khoản" để ghi cho mượn hoặc chia tiền với bạn bè.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
}

class _FriendDebtCard extends StatelessWidget {
  const _FriendDebtCard({required this.debt});

  final FriendDebt debt;

  Future<void> _openGroups(BuildContext context) async {
    final groupId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final g in debt.groups)
              ListTile(
                leading: Icon(g.memberCount == 2 ? Icons.person_rounded : Icons.people_rounded),
                title: Text(g.name, overflow: TextOverflow.ellipsis),
                subtitle: Text('${g.memberCount} người'),
                onTap: () => Navigator.of(sheetContext).pop(g.id),
              ),
          ],
        ),
      ),
    );
    if (groupId != null && context.mounted) await context.push('${AppRoute.debtBook}/$groupId');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final amount = formatVndForDisplay(BigInt.parse(debt.netAmount).abs().toString());
    final (String line, Color color) = switch (debt.sign) {
      1 => ('${debt.displayName} nợ bạn $amount', colorScheme.primary),
      -1 => ('Bạn nợ ${debt.displayName} $amount', colorScheme.error),
      _ => ('Đã cân bằng', colorScheme.onSurfaceVariant),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: () => _openGroups(context),
        title: Text(debt.displayName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(line, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        trailing: Text('${debt.groups.length} sổ', style: TextStyle(color: colorScheme.onSurfaceVariant)),
      ),
    );
  }
}
```

**Lưu ý cho người làm:**
- `TabHeader.text` đã có sẵn ([friends_screen.dart:40](../../../mobile/lib/features/friends/presentation/friends_screen.dart#L40)).
- Ca test "chạm một người bạn" chạm vào **tên người bạn** (`title`). Dòng số nợ nằm ở `subtitle`, nên `find.text('An')` chỉ khớp đúng một widget.

- [ ] **Step 6: Chạy test**

Run: `cd mobile && flutter test -j 1 test/features/debt_book && flutter analyze lib/features/debt_book`
Expected: PASS toàn bộ; `No issues found!`.

- [ ] **Step 7: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/debt_book/presentation mobile/lib/core/router/app_router.dart mobile/test/features/debt_book/debt_book_screen_test.dart
git commit -m "feat(mobile): màn Sổ nợ và bước chọn bạn để ghi khoản ngoài nhóm"
```

---

### Task 7: Mobile — tab thứ 5, route, chế độ ẩn ở chi tiết nhóm

**Files:**
- Modify: `mobile/lib/core/widgets/main_shell.dart`
- Modify: `mobile/lib/core/router/app_router.dart:51-117` (ShellRoute)
- Modify: `mobile/lib/features/groups/presentation/group_detail_screen.dart:69-83` (nút "Cấu hình nhóm")
- Test: `mobile/test/core/widgets/main_shell_test.dart` (tạo mới)
- Test: thêm 1 ca vào test sẵn có của `GroupDetailScreen`. Tìm file bằng `grep -rl "GroupDetailScreen(" mobile/test`.

**Interfaces:**
- Consumes: `DebtBookScreen`, `AppRoute.debtBook` (Task 6); `GroupDetail.isHidden` (Task 5).
- Produces: thứ tự tab mới là 0 Trang chủ, 1 Nhóm, 2 Bạn bè, 3 Sổ nợ, 4 Hồ sơ.

- [ ] **Step 1: Viết test hỏng (thanh tab)**

`mobile/test/core/widgets/main_shell_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/widgets/main_shell.dart';

import '../../support/screen_sizes.dart';

void main() {
  Future<List<int>> pump(WidgetTester tester) async {
    final taps = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: MainShell(currentIndex: 3, onTabChanged: taps.add, child: const SizedBox()),
    ));
    return taps;
  }

  testWidgets('có 5 tab, "Sổ nợ" là tab số 3, "Hồ sơ" là số 4', (tester) async {
    final taps = await pump(tester);

    await tester.tap(find.text('Sổ nợ'));
    await tester.tap(find.text('Hồ sơ'));

    expect(taps, [3, 4]);
  });

  testWidgets('5 tab không tràn ở máy 320dp', (tester) async {
    useScreen(tester, smallPhone);
    await pump(tester);
  });
}
```

- [ ] **Step 2: Chạy để thấy hỏng**

Run: `cd mobile && flutter test -j 1 test/core/widgets/main_shell_test.dart`
Expected: FAIL, không tìm thấy text 'Sổ nợ'.

- [ ] **Step 3: Thanh tab**

`main_shell.dart`:
- Thay khối `Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [ ...4 _NavItem... ])` bằng:

```dart
            child: Row(
              children: [
                for (final (i, icon, label) in const [
                  (0, Icons.home_rounded, 'Trang chủ'),
                  (1, Icons.groups_rounded, 'Nhóm'),
                  // Bắt tay — khác hẳn icon Nhóm, cùng icon với dòng "Bạn bè từ…" trong danh sách bạn.
                  (2, Icons.handshake_rounded, 'Bạn bè'),
                  (3, Icons.menu_book_rounded, 'Sổ nợ'),
                  (4, Icons.person_rounded, 'Hồ sơ'),
                ])
                  // Expanded: 5 tab chia đều bề ngang; padding cố định cũ tràn ở máy 320dp.
                  Expanded(
                    child: _NavItem(
                      icon: icon,
                      label: label,
                      isActive: currentIndex == i,
                      onTap: () => onTabChanged(i),
                    ),
                  ),
              ],
            ),
```

- Trong `_NavItem.build`:
  - Đổi `padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)` thành `padding: const EdgeInsets.symmetric(vertical: 4)`.
  - Đổi `padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4)` (của `AnimatedContainer`) thành `padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)`.
  - Thêm `maxLines: 1, overflow: TextOverflow.ellipsis,` vào `Text(label, …)`.

- [ ] **Step 4: Route**

`app_router.dart` trong `ShellRoute.builder`, thay khối chọn `currentIndex` và `switch` bằng:

```dart
          final location = state.matchedLocation;
          int currentIndex = 0;
          if (location.startsWith(AppRoute.groups)) {
            currentIndex = 1;
          } else if (location.startsWith(AppRoute.friends)) {
            currentIndex = 2;
          } else if (location.startsWith(AppRoute.debtBook)) {
            currentIndex = 3;
          } else if (location.startsWith(AppRoute.profile)) {
            currentIndex = 4;
          }

          return MainShell(
            currentIndex: currentIndex,
            onTabChanged: (index) {
              switch (index) {
                case 0:
                  GoRouter.of(context).go(AppRoute.home);
                case 1:
                  GoRouter.of(context).go(AppRoute.groups);
                case 2:
                  GoRouter.of(context).go(AppRoute.friends);
                case 3:
                  GoRouter.of(context).go(AppRoute.debtBook);
                case 4:
                  GoRouter.of(context).go(AppRoute.profile);
              }
            },
            child: child,
          );
```

Trong `routes:` của `ShellRoute`, thêm sau route `AppRoute.friends`:

```dart
          GoRoute(
            path: AppRoute.debtBook,
            name: 'debt-book',
            builder: (context, state) => const DebtBookScreen(),
          ),
          // Sổ nợ riêng mở bằng màn chi tiết nhóm sẵn có; nằm dưới /debt-book để tab "Sổ nợ" vẫn sáng.
          GoRoute(
            path: '${AppRoute.debtBook}/:id',
            name: 'debt-book-group',
            builder: (context, state) => GroupDetailScreen(groupId: state.pathParameters['id']!),
          ),
```

Thêm import: `import '../../features/debt_book/presentation/debt_book_screen.dart';`.

- [ ] **Step 5: Viết test hỏng (chi tiết nhóm ẩn)**

Mở file test của `GroupDetailScreen` đã tìm ở phần Files. Thêm một ca, chép nguyên cách dựng màn của ca đầu tiên trong file, chỉ khác dữ liệu nhóm có `kind: 'HIDDEN'`:

```dart
  testWidgets('nhóm ẩn (Sổ nợ) không có nút Cấu hình nhóm', (tester) async {
    // Dựng màn giống ca đầu file, với GroupDetail có kind: 'HIDDEN'.
    expect(find.byTooltip('Cấu hình nhóm'), findsNothing);
  });
```

Run: `cd mobile && flutter test -j 1 <file đó> -n "nhóm ẩn"`
Expected: FAIL, nút vẫn hiện.

- [ ] **Step 6: Ẩn nút cấu hình**

`group_detail_screen.dart`, đổi `if (group != null)` ngay trước `IconButton(tooltip: 'Cấu hình nhóm'` thành:

```dart
          // Nhóm ẩn (Sổ nợ): không đổi tên, không rời, không lưu trữ — backend cũng chặn.
          if (group != null && !group.isHidden)
```

- [ ] **Step 7: Chạy test**

Run: `cd mobile && flutter test -j 1 test/core/widgets/main_shell_test.dart test/features/debt_book <file test GroupDetailScreen> && flutter analyze`
Expected: PASS; `No issues found!`.

- [ ] **Step 8: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/core mobile/lib/features/groups/presentation/group_detail_screen.dart mobile/test
git commit -m "feat(mobile): tab Sổ nợ trên thanh điều hướng và ẩn cấu hình ở nhóm ẩn"
```

---

### Task 8: Kiểm tra toàn bộ

**Files:** không thêm file. Chỉ sửa nếu kiểm tra lộ ra lỗi.

- [ ] **Step 1: Backend unit + kiểu**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx jest`
Expected: mọi suite PASS.

- [ ] **Step 2: Backend tích hợp**

Run: `cd backend && npm run test:integration -- hidden-groups groups`
Expected: PASS. Lỗi ở `friend-debt.integration.spec.ts` là lỗi có sẵn từ commit `f5a4938` (đã ghi nhận trong review), nằm ngoài phạm vi kế hoạch này.

- [ ] **Step 3: Mobile**

Run: `cd mobile && flutter analyze && flutter test -j 1`
Expected: `No issues found!`; mọi test PASS. Lỗi biên dịch ở `test/features/friends/friends_screen_test.dart:86` là lỗi có sẵn từ commit `f5a4938`, nằm ngoài phạm vi.

- [ ] **Step 4: Chạy app thật**

Dùng skill `run` hoặc `kiem-thu-qc`. Kịch bản: đăng nhập hai tài khoản đã là bạn → tab "Sổ nợ" → "Ghi khoản" → chọn bạn → Tiếp → ghi "cho mượn 200.000" (người chịu chỉ gồm bạn) → quay lại tab, thấy "… nợ bạn 200.000 ₫". Đăng nhập tài khoản kia, thấy "Bạn nợ … 200.000 ₫". Mở sổ, trả bằng QR, số về "Đã cân bằng". Mở tab "Nhóm", không thấy nhóm ẩn.

- [ ] **Step 5: Báo cáo người dùng**

Tóm tắt kết quả từng bước, kèm số test đạt/hỏng thật. Hỏi có commit phần còn lại và mở PR không.
