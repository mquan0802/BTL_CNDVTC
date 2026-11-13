# Home hoạt động thật và "Bạn cần trả" — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Màn Home hiển thị dữ liệu thật (tên, số dư, trạng thái đồng bộ) và nút Thanh toán mở danh sách "Bạn cần trả" có phân trang.

**Architecture:** Backend thêm `GET /users/me/payables` trong module `balances`: lấy các nhóm mình đang ở, chạy gợi ý thanh toán có sẵn cho từng nhóm, giữ dòng mình là người trả, sắp và cắt trang trong bộ nhớ. Mobile thêm màn `PayablesScreen` (mẫu giống màn Nhắc nợ), bấm dòng mở `SettlementPlanScreen` có sẵn. Thẻ số dư Home tính trên máy từ `myBalance` của danh sách nhóm.

**Tech Stack:** NestJS + TypeORM (raw SQL) + Jest; Flutter + Riverpod 3 + go_router.

**Spec:** `docs/superpowers/specs/2026-11-14-home-ban-can-tra-design.md`

## Global Constraints

- Mọi chữ trên giao diện, comment và tài liệu viết tiếng Việt có dấu.
- Tiền là chuỗi số nguyên (MoneyString), tính bằng `bigint` (backend) / `BigInt` (mobile); không dùng `number`/`double` cho tiền.
- Phân trang: `PageNumberPaginationQueryDto`, mặc định 20/trang.
- Test mobile chạy tuần tự: `flutter test -j 1 …` (chạy song song bị treo — lỗi có sẵn của repo).
- Test tích hợp chạy trên DB dùng chung (Neon) → test mới **phải tự xoá dữ liệu của mình** ở `afterAll`.
- **Không tự `git commit`.** Mỗi bước "Commit" nghĩa là: dừng, tóm tắt thay đổi, hỏi người dùng; chỉ commit khi được đồng ý.
- Giữ kiểu xuống dòng gốc của từng file (repo trộn LF/CRLF) — sửa bằng công cụ Edit, không ghi đè bằng Python không có `newline=''`.

---

## Bản đồ file

| File | Việc |
|---|---|
| `backend/src/modules/balances/dto/balances.dto.ts` | Sửa: thêm `PayableItemDto`, `PayablePageDto` |
| `backend/src/modules/balances/balances.service.ts` | Sửa: thêm `listMyPayables`, `payeeProfiles` |
| `backend/src/modules/balances/balances.service.spec.ts` | Tạo: unit test `listMyPayables` |
| `backend/src/modules/balances/balances.controller.ts` | Sửa: thêm `GET users/me/payables` |
| `backend/src/test-support/integration-module.ts` | Sửa: thêm `purgeSeeded` |
| `backend/src/modules/balances/payables.integration.spec.ts` | Tạo: test tích hợp |
| `mobile/lib/features/balances/domain/payable.dart` | Tạo: `Payable`, `PayablePage` |
| `mobile/lib/features/balances/data/balances_service.dart` | Sửa: thêm `listMyPayables` |
| `mobile/test/features/balances/balances_service_test.dart` | Sửa: thêm test `listMyPayables` |
| `mobile/lib/features/balances/presentation/payables_screen.dart` | Tạo: màn Bạn cần trả |
| `mobile/lib/core/router/app_router.dart` | Sửa: `AppRoute.payables` + GoRoute |
| `mobile/test/features/balances/payables_screen_test.dart` | Tạo: widget test |
| `mobile/lib/features/home/domain/balance_summary.dart` | Tạo: `summarizeBalances` |
| `mobile/test/features/home/balance_summary_test.dart` | Tạo: unit test |
| `mobile/lib/features/home/presentation/home_screen.dart` | Sửa: đầu trang, bỏ tab, thẻ số dư, nhãn đồng bộ, nút Thanh toán |
| `mobile/test/features/home/home_screen_test.dart` | Tạo: widget test |

---

### Task 1: Backend — `BalancesService.listMyPayables`

**Files:**
- Modify: `backend/src/modules/balances/dto/balances.dto.ts` (thêm vào cuối file)
- Modify: `backend/src/modules/balances/balances.service.ts`
- Create: `backend/src/modules/balances/balances.service.spec.ts`

**Interfaces:**
- Consumes: `BalancesService.getSettlementSuggestions(groupId)` và `getBalances(groupId)` có sẵn; `parseMoney`, `formatMoney` từ `src/common/money`.
- Produces: `BalancesService.listMyPayables(userId: string, page: number, limit: number): Promise<PayablePageDto>`; `PayablePageDto { items: PayableItemDto[]; page: number; limit: number; total: number; totalAmount: string }`; `PayableItemDto { groupId; groupName; memberId; displayName; avatarUrl: string | null; amount }`.

- [ ] **Step 1: Thêm DTO vào cuối `balances.dto.ts`**

```ts
export class PayableItemDto {
  @ApiProperty({ description: 'UUID nhóm' })
  groupId: string;

  @ApiProperty({ example: 'Nhóm Đà Lạt' })
  groupName: string;

  @ApiProperty({ description: 'group_member_id người nhận (khớp toMemberId của gợi ý thanh toán)' })
  memberId: string;

  @ApiProperty({ example: 'Hà' })
  displayName: string;

  @ApiProperty({ nullable: true, type: String })
  avatarUrl: string | null;

  @ApiProperty({ description: 'Số tiền mình cần trả (MoneyString, nguyên dương)', example: '200000' })
  amount: string;
}

export class PayablePageDto {
  @ApiProperty({ type: [PayableItemDto] })
  items: PayableItemDto[];

  @ApiProperty({ example: 1 })
  page: number;

  @ApiProperty({ example: 20 })
  limit: number;

  @ApiProperty({ description: 'Tổng số dòng trên mọi trang', example: 5 })
  total: number;

  @ApiProperty({ description: 'Tổng tiền mình cần trả trên mọi trang (MoneyString)', example: '450000' })
  totalAmount: string;
}
```

- [ ] **Step 2: Viết test thất bại — tạo `balances.service.spec.ts`**

```ts
import { Repository } from 'typeorm';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import { BalancesService } from './balances.service';

const GROUPS = [
  { myMemberId: 'me-a', groupId: 'g-a', groupName: 'Đà Lạt' },
  { myMemberId: 'me-b', groupId: 'g-b', groupName: 'Phòng trọ' }
];

const SUGGESTIONS: Record<string, { fromMemberId: string; toMemberId: string; amount: string }[]> = {
  'g-a': [
    { fromMemberId: 'me-a', toMemberId: 'm-ha', amount: '200000' },
    // Người khác nợ mình — không được hiện.
    { fromMemberId: 'm-x', toMemberId: 'me-a', amount: '999000' }
  ],
  'g-b': [
    { fromMemberId: 'me-b', toMemberId: 'm-minh', amount: '150000' },
    { fromMemberId: 'me-b', toMemberId: 'm-lan', amount: '200000' }
  ]
};

const PROFILES = [
  { memberId: 'm-ha', displayName: 'Hà', avatarUrl: null },
  { memberId: 'm-lan', displayName: 'Lan', avatarUrl: 'https://a/lan.png' },
  { memberId: 'm-minh', displayName: 'Minh', avatarUrl: null }
];

/** `memberRepo.query` giả: câu lấy nhóm trả GROUPS, câu lấy tên trả các hồ sơ được hỏi. */
function makeService(groups = GROUPS) {
  const query = jest.fn((sql: string, params: unknown[]): Promise<unknown[]> => {
    if (sql.includes('JOIN groups')) return Promise.resolve(groups);
    if (sql.includes('JOIN users')) {
      const ids = params[0] as string[];
      return Promise.resolve(PROFILES.filter((p) => ids.includes(p.memberId)));
    }
    return Promise.reject(new Error(`SQL không mong đợi: ${sql}`));
  });
  const service = new BalancesService(
    { query } as unknown as Repository<GroupMemberEntity>,
    {} as UsersService
  );
  jest
    .spyOn(service, 'getSettlementSuggestions')
    .mockImplementation((groupId: string) => Promise.resolve({ suggestions: SUGGESTIONS[groupId] ?? [] }));
  return { service, query };
}

describe('BalancesService.listMyPayables', () => {
  it('gộp dòng mình là người trả ở mọi nhóm, nhiều tiền trước, bằng tiền thì theo groupId', async () => {
    const { service } = makeService();

    const page = await service.listMyPayables('u-me', 1, 20);

    expect(page).toEqual({
      items: [
        { groupId: 'g-a', groupName: 'Đà Lạt', memberId: 'm-ha', displayName: 'Hà', avatarUrl: null, amount: '200000' },
        {
          groupId: 'g-b',
          groupName: 'Phòng trọ',
          memberId: 'm-lan',
          displayName: 'Lan',
          avatarUrl: 'https://a/lan.png',
          amount: '200000'
        },
        { groupId: 'g-b', groupName: 'Phòng trọ', memberId: 'm-minh', displayName: 'Minh', avatarUrl: null, amount: '150000' }
      ],
      page: 1,
      limit: 20,
      total: 3,
      totalAmount: '550000'
    });
  });

  it('cắt trang; total và totalAmount tính trên mọi trang; chỉ tra tên người trong trang', async () => {
    const { service, query } = makeService();

    const page2 = await service.listMyPayables('u-me', 2, 2);

    expect(page2.items.map((i) => i.memberId)).toEqual(['m-minh']);
    expect(page2).toMatchObject({ page: 2, limit: 2, total: 3, totalAmount: '550000' });
    const profileCall = query.mock.calls.find(([sql]) => sql.includes('JOIN users'));
    expect(profileCall?.[1]).toEqual([['m-minh']]);
  });

  it('trang vượt quá số trang: items rỗng, không tra tên', async () => {
    const { service, query } = makeService();

    const page = await service.listMyPayables('u-me', 9, 20);

    expect(page).toMatchObject({ items: [], total: 3, totalAmount: '550000' });
    expect(query.mock.calls.some(([sql]) => sql.includes('JOIN users'))).toBe(false);
  });

  it('không ở nhóm nào: trang rỗng, totalAmount "0"', async () => {
    const { service } = makeService([]);

    await expect(service.listMyPayables('u-me', 1, 20)).resolves.toEqual({
      items: [],
      page: 1,
      limit: 20,
      total: 0,
      totalAmount: '0'
    });
  });

  it('bất biến: totalAmount bằng đúng số dư âm của mình (thuật toán gợi ý thật)', async () => {
    const { service } = makeService([{ myMemberId: 'me-a', groupId: 'g-a', groupName: 'Đà Lạt' }]);
    (service.getSettlementSuggestions as jest.Mock).mockRestore();
    jest.spyOn(service, 'getBalances').mockResolvedValue({ 'me-a': '-300000', 'm-ha': '200000', 'm-lan': '100000' });

    const page = await service.listMyPayables('u-me', 1, 20);

    expect(page.totalAmount).toBe('300000');
    expect(page.items.map((i) => [i.memberId, i.amount])).toEqual([
      ['m-ha', '200000'],
      ['m-lan', '100000']
    ]);
  });
});
```

- [ ] **Step 3: Chạy test, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/balances/balances.service.spec.ts`
Expected: FAIL — `service.listMyPayables is not a function`.

- [ ] **Step 4: Viết mã trong `balances.service.ts`**

Đổi dòng import DTO:

```ts
import {
  GroupBalancesResponseDto,
  MemberBalanceDto,
  PayablePageDto,
  SettlementSuggestionsResponseDto
} from './dto/balances.dto';
```

Thêm hai hàm ngay sau `getSettlementSuggestions` (trước `getBalances`):

```ts
  /**
   * "Bạn cần trả" (spec 2026-11-14 Mục 4.1): các dòng `fromMemberId = tôi` trong gợi ý thanh toán của từng
   * nhóm mình đang ở. Dòng do thuật toán tính ra mỗi lần gọi nên sắp và cắt trang trong bộ nhớ, không
   * LIMIT/OFFSET trong SQL được. Nhóm đã lưu trữ tự nhiên rỗng vì lưu trữ đòi số dư cả nhóm bằng 0.
   */
  async listMyPayables(userId: string, page: number, limit: number): Promise<PayablePageDto> {
    const groups = await this.memberRepo.query<{ myMemberId: string; groupId: string; groupName: string }[]>(
      `SELECT gm.id AS "myMemberId", gm.group_id AS "groupId", g.name AS "groupName"
         FROM group_members gm
         JOIN groups g ON g.id = gm.group_id
        WHERE gm.user_id = $1 AND gm.left_at IS NULL`,
      [userId]
    );
    // ponytail: mỗi nhóm một truy vấn số dư; người ở hàng trăm nhóm thì gộp thành một câu GROUP BY group_id, member_id.
    const perGroup = await Promise.all(
      groups.map(async (g) => {
        const { suggestions } = await this.getSettlementSuggestions(g.groupId);
        return suggestions
          .filter((s) => s.fromMemberId === g.myMemberId)
          .map((s) => ({ groupId: g.groupId, groupName: g.groupName, memberId: s.toMemberId, amount: s.amount }));
      })
    );
    const rows = perGroup.flat().sort((a, b) => {
      const diff = parseMoney(b.amount) - parseMoney(a.amount);
      if (diff !== 0n) return diff > 0n ? 1 : -1;
      if (a.groupId !== b.groupId) return a.groupId < b.groupId ? -1 : 1;
      return a.memberId < b.memberId ? -1 : a.memberId > b.memberId ? 1 : 0;
    });
    const totalAmount = formatMoney(rows.reduce((sum, r) => sum + parseMoney(r.amount), 0n));
    const slice = rows.slice((page - 1) * limit, page * limit);
    const profiles = await this.payeeProfiles(slice.map((r) => r.memberId));
    return {
      items: slice.map((r) => ({
        ...r,
        displayName: profiles.get(r.memberId)?.displayName ?? 'Thành viên',
        avatarUrl: profiles.get(r.memberId)?.avatarUrl ?? null
      })),
      page,
      limit,
      total: rows.length,
      totalAmount
    };
  }

  /** Tên và ảnh của người nhận — kể cả người đã rời nhóm (vẫn có số dư lịch sử). */
  private async payeeProfiles(
    memberIds: string[]
  ): Promise<Map<string, { displayName: string; avatarUrl: string | null }>> {
    if (memberIds.length === 0) return new Map();
    const rows = await this.memberRepo.query<{ memberId: string; displayName: string; avatarUrl: string | null }[]>(
      `SELECT gm.id AS "memberId", u.username AS "displayName", u.avatar_url AS "avatarUrl"
         FROM group_members gm
         JOIN users u ON u.id = gm.user_id
        WHERE gm.id = ANY($1::uuid[])`,
      [memberIds]
    );
    return new Map(rows.map((r) => [r.memberId, r]));
  }
```

- [ ] **Step 5: Chạy test, xác nhận qua**

Run: `cd backend && npx jest src/modules/balances/balances.service.spec.ts`
Expected: PASS, 5 test.

- [ ] **Step 6: Kiểu và lint**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx eslint src/modules/balances`
Expected: không lỗi.

- [ ] **Step 7: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/balances/dto/balances.dto.ts backend/src/modules/balances/balances.service.ts backend/src/modules/balances/balances.service.spec.ts
git commit -m "feat(balances): tính danh sách người mình cần trả trên mọi nhóm"
```

---

### Task 2: Backend — endpoint `GET /users/me/payables` + test tích hợp

**Files:**
- Modify: `backend/src/modules/balances/balances.controller.ts`
- Modify: `backend/src/test-support/integration-module.ts` (thêm `purgeSeeded` cuối file)
- Create: `backend/src/modules/balances/payables.integration.spec.ts`

**Interfaces:**
- Consumes: `BalancesService.listMyPayables` (Task 1); `createIntegrationModule`, `seedGroup`, `seedExpense` có sẵn.
- Produces: HTTP `GET /users/me/payables?page&limit` → `{ data: PayablePageDto }` (bọc envelope bởi interceptor có sẵn); helper `purgeSeeded(ds, { groupIds, userIds })`.

- [ ] **Step 1: Thêm `purgeSeeded` vào cuối `integration-module.ts`**

```ts
/**
 * Xoá nhóm và người dùng do test tạo — DB test là DB dùng chung, không được để rác (ngày 2026-11-14 đã phải
 * dọn hơn 20.000 user test). `ledger_entries` chỉ ghi thêm (trigger chặn xoá) nên giữ nguyên.
 */
export async function purgeSeeded(ds: DataSource, seeded: { groupIds: string[]; userIds: string[] }): Promise<void> {
  const { groupIds, userIds } = seeded;
  await ds.query(
    `DELETE FROM expense_shares WHERE expense_id IN (SELECT id FROM expenses WHERE group_id = ANY($1::uuid[]))`,
    [groupIds]
  );
  await ds.query(`DELETE FROM expenses WHERE group_id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM group_members WHERE group_id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM groups WHERE id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM users WHERE id = ANY($1::uuid[])`, [userIds]);
}
```

- [ ] **Step 2: Viết test tích hợp — tạo `payables.integration.spec.ts`**

```ts
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { createIntegrationModule, purgeSeeded, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { BalancesService } from './balances.service';

describe('Bạn cần trả — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let balances: BalancesService;
  let expenses: ExpensesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    balances = moduleRef.get(BalancesService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  });

  async function group(memberCount: number) {
    const g = await seedGroup(ds, memberCount);
    seeded.groupIds.push(g.groupId);
    seeded.userIds.push(...g.userIds);
    return g;
  }

  async function join(groupId: string, userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'MEMBER') RETURNING id`,
      [groupId, userId]
    );
    return row.id;
  }

  it('gộp khoản mình nợ ở mọi nhóm; bỏ nhóm mình là chủ nợ và nhóm đã rời', async () => {
    // G1: A trả 300.000 chia đều A, B, X → X nợ A 100.000.
    const g1 = await group(3);
    const x = g1.userIds[2];
    await seedExpense(expenses, {
      groupId: g1.groupId,
      payerUserId: g1.userIds[0],
      payerMemberId: g1.memberIds[0],
      participantMemberIds: g1.memberIds,
      amount: '300000'
    });

    // G2: C trả 100.000 chia đều C, X → X nợ C 50.000.
    const g2 = await group(1);
    const xInG2 = await join(g2.groupId, x);
    await seedExpense(expenses, {
      groupId: g2.groupId,
      payerUserId: g2.userIds[0],
      payerMemberId: g2.memberIds[0],
      participantMemberIds: [g2.memberIds[0], xInG2],
      amount: '100000'
    });

    // G3: X trả 80.000 chia đều X, E → E nợ X; X không phải trả ai ở đây.
    const g3 = await group(1);
    const xInG3 = await join(g3.groupId, x);
    await seedExpense(expenses, {
      groupId: g3.groupId,
      payerUserId: x,
      payerMemberId: xInG3,
      participantMemberIds: [xInG3, g3.memberIds[0]],
      amount: '80000'
    });

    // G4: Y trả 60.000 chia đều Y, X rồi X rời nhóm → không còn hiện.
    const g4 = await group(1);
    const xInG4 = await join(g4.groupId, x);
    await seedExpense(expenses, {
      groupId: g4.groupId,
      payerUserId: g4.userIds[0],
      payerMemberId: g4.memberIds[0],
      participantMemberIds: [g4.memberIds[0], xInG4],
      amount: '60000'
    });
    await ds.query(`UPDATE group_members SET left_at = now() WHERE id = $1`, [xInG4]);

    const page1 = await balances.listMyPayables(x, 1, 1);
    const page2 = await balances.listMyPayables(x, 2, 1);

    expect(page1).toMatchObject({ page: 1, limit: 1, total: 2, totalAmount: '150000' });
    expect(page1.items).toEqual([
      {
        groupId: g1.groupId,
        groupName: 'Nhóm test',
        memberId: g1.memberIds[0],
        displayName: 'user0',
        avatarUrl: null,
        amount: '100000'
      }
    ]);
    expect(page2.items).toEqual([
      {
        groupId: g2.groupId,
        groupName: 'Nhóm test',
        memberId: g2.memberIds[0],
        displayName: 'user0',
        avatarUrl: null,
        amount: '50000'
      }
    ]);
  });
});
```

- [ ] **Step 3: Chạy test tích hợp, xác nhận qua**

Run: `cd backend && npx jest --config jest.integration.config.js --runInBand src/modules/balances/payables.integration.spec.ts`
Expected: PASS, 1 test. (Service đã có từ Task 1 nên test này qua ngay — mục đích là khẳng định SQL thật đúng cột/bảng.) Nếu `purgeSeeded` lỗi khoá ngoại: đọc tên bảng trong thông báo lỗi, thêm câu DELETE cho bảng đó **trước** câu đang lỗi, chạy lại.

- [ ] **Step 4: Kiểm không còn rác sau test**

Run (từ `backend/`):

```bash
node -e "require('dotenv').config();const{Client}=require('pg');const c=new Client({connectionString:process.env.DATABASE_URL});c.connect().then(()=>c.query(\"SELECT count(*)::int n FROM users WHERE email LIKE '%@test.local'\")).then(r=>{console.log(r.rows[0]);return c.end()})" 2>/dev/null
```

Expected: `{ n: 0 }` (nếu trước đó DB sạch; nếu khác 0 thì so với số trước khi chạy — không được tăng).

- [ ] **Step 5: Thêm endpoint vào `balances.controller.ts`**

Sửa import đầu file:

```ts
import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { PageNumberPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { BalancesService } from './balances.service';
import { GroupBalancesResponseDto, PayablePageDto, SettlementSuggestionsResponseDto } from './dto/balances.dto';
```

Thêm handler cuối class:

```ts
  @Get('users/me/payables')
  @SwaggerDoc({
    summary: 'Những người mình cần trả trên mọi nhóm (phân trang số trang)',
    description:
      'Gộp các dòng mình là người trả trong gợi ý thanh toán của từng nhóm đang tham gia. Sắp theo số tiền giảm dần, bằng tiền thì theo groupId rồi memberId. `totalAmount` là tổng của mọi trang.',
    responseType: PayablePageDto
  })
  listMyPayables(@CurrentUser() user: UserEntity, @Query() query: PageNumberPaginationQueryDto) {
    return this.balancesService.listMyPayables(user.id, query.page ?? 1, query.limit ?? 20);
  }
```

- [ ] **Step 6: Build, lint, toàn bộ unit test backend**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx eslint src/modules/balances src/test-support && npx jest`
Expected: không lỗi kiểu/lint; mọi unit test PASS.

- [ ] **Step 7: Thử endpoint thật (tuỳ chọn, nếu server dev đang chạy)**

Run: `curl -s -H "Authorization: Bearer <token>" "http://localhost:3000/users/me/payables?page=1&limit=20"`
Expected: `{"data":{"items":[…],"page":1,"limit":20,"total":…,"totalAmount":"…"}}`. Chỉnh tiền tố đường dẫn nếu app có `globalPrefix`.

- [ ] **Step 8: Commit (hỏi người dùng trước)**

```bash
git add backend/src/modules/balances/balances.controller.ts backend/src/test-support/integration-module.ts backend/src/modules/balances/payables.integration.spec.ts
git commit -m "feat(balances): API GET /users/me/payables có phân trang"
```

---

### Task 3: Mobile — model `PayablePage` + `BalancesService.listMyPayables`

**Files:**
- Create: `mobile/lib/features/balances/domain/payable.dart`
- Modify: `mobile/lib/features/balances/data/balances_service.dart`
- Modify: `mobile/test/features/balances/balances_service_test.dart`

**Interfaces:**
- Consumes: `GET /users/me/payables` (Task 2).
- Produces: `class Payable { groupId, groupName, memberId, displayName, String? avatarUrl, amount }`; `class PayablePage { List<Payable> items; int page; int limit; int total; String totalAmount; int get pageCount }`; `BalancesService.listMyPayables({int page = 1, int limit = 20}) → Future<PayablePage>`.

- [ ] **Step 1: Viết test thất bại — thêm vào `main()` của `balances_service_test.dart`**

Thêm import đầu file: `import 'package:group_expense/features/balances/domain/payable.dart';` (chỉ cần nếu analyzer báo thiếu kiểu; test dưới không gọi tên kiểu nên có thể bỏ).

```dart
  test('listMyPayables gửi page/limit và đọc trang', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.path, '/users/me/payables');
        expect(o.queryParameters, {'page': 2, 'limit': 20});
        h.resolve(Response(
          requestOptions: o,
          statusCode: 200,
          data: {
            'data': {
              'items': [
                {
                  'groupId': 'g1',
                  'groupName': 'Đà Lạt',
                  'memberId': 'm-ha',
                  'displayName': 'Hà',
                  'avatarUrl': null,
                  'amount': '200000',
                },
              ],
              'page': 2,
              'limit': 20,
              'total': 21,
              'totalAmount': '450000',
            },
          },
        ));
      }));

    final page = await BalancesService(dio: dio).listMyPayables(page: 2);

    expect(page.items.single.groupName, 'Đà Lạt');
    expect(page.items.single.memberId, 'm-ha');
    expect(page.items.single.amount, '200000');
    expect(page.totalAmount, '450000');
    expect(page.pageCount, 2);
  });
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `cd mobile && flutter test -j 1 test/features/balances/balances_service_test.dart`
Expected: FAIL — lỗi biên dịch `listMyPayables` chưa có.

- [ ] **Step 3: Tạo `domain/payable.dart`**

```dart
/// Một dòng "Bạn cần trả" (spec 2026-11-14): mình nợ [displayName] số [amount] trong nhóm [groupName].
class Payable {
  const Payable({
    required this.groupId,
    required this.groupName,
    required this.memberId,
    required this.displayName,
    required this.avatarUrl,
    required this.amount,
  });

  factory Payable.fromJson(Map<String, dynamic> json) => Payable(
        groupId: json['groupId'] as String,
        groupName: json['groupName'] as String,
        memberId: json['memberId'] as String,
        displayName: json['displayName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        amount: json['amount'] as String,
      );

  final String groupId;
  final String groupName;

  /// `group_members.id` của người nhận.
  final String memberId;
  final String displayName;
  final String? avatarUrl;

  /// MoneyString nguyên dương.
  final String amount;
}

class PayablePage {
  const PayablePage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalAmount,
  });

  factory PayablePage.fromJson(Map<String, dynamic> json) => PayablePage(
        items: (json['items'] as List<dynamic>).map((e) => Payable.fromJson(e as Map<String, dynamic>)).toList(),
        page: json['page'] as int,
        limit: json['limit'] as int,
        total: json['total'] as int,
        totalAmount: json['totalAmount'] as String,
      );

  final List<Payable> items;
  final int page;
  final int limit;
  final int total;

  /// Tổng tiền trên mọi trang (MoneyString).
  final String totalAmount;

  /// Không nợ ai vẫn tính là 1 trang để thanh phân trang hiện "Trang 1 / 1".
  int get pageCount => total == 0 ? 1 : (total + limit - 1) ~/ limit;
}
```

- [ ] **Step 4: Thêm hàm vào `BalancesService`** (ngay sau `getSuggestions`; thêm `import '../domain/payable.dart';` đầu file)

```dart
  /// "Bạn cần trả" (spec 2026-11-14): người mình đang nợ trên mọi nhóm, phân trang ở máy chủ.
  Future<PayablePage> listMyPayables({int page = 1, int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/users/me/payables',
      queryParameters: {'page': page, 'limit': limit},
    );
    return PayablePage.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
```

- [ ] **Step 5: Chạy test, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/balances/balances_service_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/balances/domain/payable.dart mobile/lib/features/balances/data/balances_service.dart mobile/test/features/balances/balances_service_test.dart
git commit -m "feat(mobile): gọi API danh sách người mình cần trả"
```

---

### Task 4: Mobile — màn `PayablesScreen` + route `/payables`

**Files:**
- Create: `mobile/lib/features/balances/presentation/payables_screen.dart`
- Modify: `mobile/lib/core/router/app_router.dart`
- Create: `mobile/test/features/balances/payables_screen_test.dart`

**Interfaces:**
- Consumes: `balancesServiceProvider`, `BalancesService.listMyPayables` (Task 3); `groupDetailProvider` (`core/offline/cache/offline_providers.dart`); `connectivityStateProvider`, `ConnectivityState` (`core/offline/cache/network_status.dart`); `SettlementPlanScreen({required GroupDetail group})`; `amountsHiddenProvider`, `maskAmount`; `formatVndForDisplay`; `userMessage`.
- Produces: `AppRoute.payables = '/payables'`; `PayablesScreen({Future<void> Function(BuildContext, GroupDetail) openPlan})`.

- [ ] **Step 1: Viết test thất bại — tạo `payables_screen_test.dart`**

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/balances/data/balances_service.dart';
import 'package:group_expense/features/balances/domain/payable.dart';
import 'package:group_expense/features/balances/presentation/payables_screen.dart';

import '../../support/offline_fakes.dart';

/// Người 1 thuộc nhóm g2 (máy chưa có chi tiết nhóm); còn lại thuộc g1 (đã có trong máy).
Payable payable(int i) => Payable(
      groupId: i == 1 ? 'g2' : 'g1',
      groupName: i == 1 ? 'Phòng trọ' : 'Đà Lạt',
      memberId: 'm$i',
      displayName: 'Người $i',
      avatarUrl: null,
      amount: '100000',
    );

class _FakeService extends BalancesService {
  _FakeService({this.total = 25, this.fail = false}) : super(dio: Dio());

  final int total;
  final bool fail;
  final pagesRequested = <int>[];

  @override
  Future<PayablePage> listMyPayables({int page = 1, int limit = 20}) async {
    pagesRequested.add(page);
    if (fail) throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    final start = (page - 1) * limit;
    final end = (start + limit).clamp(0, total);
    return PayablePage(
      items: [for (var i = start; i < end; i++) payable(i)],
      page: page,
      limit: limit,
      total: total,
      totalAmount: '${total * 100000}',
    );
  }
}

/// Trả về danh sách groupId đã mở màn Kế hoạch thanh toán.
Future<List<String>> _pump(WidgetTester tester, _FakeService service, {bool offline = false}) async {
  final opened = <String>[];
  final router = GoRouter(initialLocation: AppRoute.payables, routes: [
    GoRoute(
      path: AppRoute.payables,
      builder: (_, __) => PayablesScreen(openPlan: (_, group) async => opened.add(group.id)),
    ),
    GoRoute(
      path: '${AppRoute.groups}/:id',
      builder: (_, state) => Scaffold(body: Text('NHÓM ${state.pathParameters['id']}')),
    ),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      balancesServiceProvider.overrideWithValue(service),
      connectivityStateProvider.overrideWithValue(offline ? ConnectivityState.deviceOffline : ConnectivityState.online),
      groupDetailProvider('g1').overrideWith((ref) => Stream.value(groupDetail())),
      groupDetailProvider('g2').overrideWith((ref) => Stream.value(null)),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('hiện tổng, tên nhóm dưới tên người và chuyển trang', (tester) async {
    final service = _FakeService();
    await _pump(tester, service);

    expect(find.text('Tổng 2.500.000 đ · 25 khoản'), findsOneWidget);
    expect(find.text('Người 0'), findsOneWidget);
    expect(find.text('Phòng trọ'), findsOneWidget);
    expect(find.text('Trang 1 / 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Trang sau'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 2]);
    expect(find.text('Trang 2 / 2'), findsOneWidget);
    expect(find.text('Người 20'), findsOneWidget);
  });

  testWidgets('bấm dòng có nhóm trong máy → mở Kế hoạch thanh toán, quay về thì tải lại', (tester) async {
    final service = _FakeService();
    final opened = await _pump(tester, service);

    await tester.tap(find.text('Người 0'));
    await tester.pumpAndSettle();

    expect(opened, ['g1']);
    expect(service.pagesRequested, [1, 1]);
  });

  testWidgets('bấm dòng có nhóm chưa có trong máy → mở trang nhóm', (tester) async {
    await _pump(tester, _FakeService());

    await tester.tap(find.text('Người 1'));
    await tester.pumpAndSettle();

    expect(find.text('NHÓM g2'), findsOneWidget);
  });

  testWidgets('không nợ ai: câu trống', (tester) async {
    await _pump(tester, _FakeService(total: 0));

    expect(find.text('Bạn không nợ ai'), findsOneWidget);
  });

  testWidgets('mất mạng: báo cần mạng, có nút Thử lại', (tester) async {
    await _pump(tester, _FakeService(fail: true), offline: true);

    expect(find.text('Cần có mạng để xem danh sách'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });

  testWidgets('lỗi tải khi có mạng: Thử lại gọi lại API', (tester) async {
    final service = _FakeService(fail: true);
    await _pump(tester, service);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(service.pagesRequested, [1, 1]);
  });
}
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `cd mobile && flutter test -j 1 test/features/balances/payables_screen_test.dart`
Expected: FAIL — lỗi biên dịch: `payables_screen.dart` và `AppRoute.payables` chưa có.

- [ ] **Step 3: Tạo `payables_screen.dart`**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/offline/cache/network_status.dart';
import '../../../core/offline/cache/offline_providers.dart';
import '../../../core/privacy/amount_visibility.dart';
import '../../../core/router/app_router.dart';
import '../../groups/data/groups_service.dart';
import '../data/balances_service.dart';
import '../domain/payable.dart';
import 'settlement_plan_screen.dart';

Future<void> _openSettlementPlan(BuildContext context, GroupDetail group) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettlementPlanScreen(group: group)));

/// "Bạn cần trả" (spec 2026-11-14, Mục 5.2): người mình đang nợ trên mọi nhóm, phân trang ở máy chủ.
/// Bấm một dòng mở màn Kế hoạch thanh toán của nhóm đó — toàn bộ luồng trả tiền nằm ở màn ấy.
class PayablesScreen extends ConsumerStatefulWidget {
  const PayablesScreen({super.key, this.openPlan = _openSettlementPlan});

  /// Mở màn Kế hoạch thanh toán. Test thay hàm này để khỏi dựng cả màn đó.
  final Future<void> Function(BuildContext context, GroupDetail group) openPlan;

  @override
  ConsumerState<PayablesScreen> createState() => _PayablesScreenState();
}

class _PayablesScreenState extends ConsumerState<PayablesScreen> {
  static const _pageSize = 20;

  int _page = 1;
  PayablePage? _data;
  Object? _error;
  bool _loading = true;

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
      final data = await ref.read(balancesServiceProvider).listMyPayables(page: _page, limit: _pageSize);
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

  /// Có chi tiết nhóm trong máy → mở Kế hoạch thanh toán; chưa có (chưa từng mở nhóm) → mở trang nhóm.
  Future<void> _open(Payable item) async {
    final sub = ref.listenManual(groupDetailProvider(item.groupId).future, (_, __) {});
    GroupDetail? group;
    try {
      group = await sub.read();
    } catch (_) {
      group = null;
    } finally {
      sub.close();
    }
    if (!mounted) return;
    if (group == null) {
      await context.push('${AppRoute.groups}/${item.groupId}');
    } else {
      await widget.openPlan(context, group);
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    return Scaffold(
      appBar: AppBar(title: const Text('Bạn cần trả')),
      body: _body(offline),
    );
  }

  Widget _body(bool offline) {
    final data = _data;
    if (_loading && data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(offline ? 'Cần có mạng để xem danh sách' : userMessage(_error!), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (data == null || data.total == 0) return const Center(child: Text('Bạn không nợ ai'));

    final scheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Tổng ${maskAmount(formatVndForDisplay(data.totalAmount), hidden: hidden)} · ${data.total} khoản',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: data.items.length,
            itemBuilder: (context, i) {
              final item = data.items[i];
              final url = item.avatarUrl;
              final hasAvatar = url != null && url.isNotEmpty;
              return ListTile(
                leading: CircleAvatar(
                  backgroundImage: hasAvatar ? NetworkImage(url) : null,
                  child: hasAvatar
                      ? null
                      : Text(item.displayName.isEmpty ? '?' : item.displayName[0].toUpperCase()),
                ),
                title: Text(item.displayName),
                subtitle: Text(item.groupName),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      maskAmount(formatVndForDisplay(item.amount), hidden: hidden),
                      style: TextStyle(fontWeight: FontWeight.w600, color: scheme.error),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                onTap: () => _open(item),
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

- [ ] **Step 4: Thêm route vào `app_router.dart`**

Thêm import (theo thứ tự chữ cái, sau dòng `admin_screen.dart`):

```dart
import '../../features/balances/presentation/payables_screen.dart';
```

Thêm GoRoute ngay sau GoRoute `AppRoute.notifications` (ngoài shell, có nút quay lại):

```dart
      // ── Bạn cần trả: người mình đang nợ trên mọi nhóm (spec 2026-11-14) ──
      GoRoute(
        path: AppRoute.payables,
        name: 'payables',
        builder: (context, state) => const PayablesScreen(),
      ),
```

Thêm hằng vào cuối class `AppRoute`:

```dart
  static const String payables = '/payables';
```

- [ ] **Step 5: Chạy test, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/balances/payables_screen_test.dart`
Expected: PASS, 6 test.

- [ ] **Step 6: Analyzer**

Run: `cd mobile && flutter analyze lib/features/balances lib/core/router test/features/balances`
Expected: `No issues found!`

- [ ] **Step 7: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/balances/presentation/payables_screen.dart mobile/lib/core/router/app_router.dart mobile/test/features/balances/payables_screen_test.dart
git commit -m "feat(mobile): màn Bạn cần trả có phân trang, bấm dòng mở kế hoạch thanh toán"
```

---

### Task 5: Mobile — hàm thuần `summarizeBalances`

**Files:**
- Create: `mobile/lib/features/home/domain/balance_summary.dart`
- Create: `mobile/test/features/home/balance_summary_test.dart`

**Interfaces:**
- Consumes: `GroupSummary` (`features/groups/data/groups_service.dart`), trường `String? myBalance`.
- Produces: `class BalanceSummary { BigInt net; BigInt receivable; BigInt payable }` (`payable` là số dương); `BalanceSummary? summarizeBalances(List<GroupSummary> groups)` — `null` khi có nhóm `myBalance == null`.

- [ ] **Step 1: Viết test thất bại — tạo `balance_summary_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/home/domain/balance_summary.dart';

GroupSummary group(String id, String? balance) =>
    GroupSummary(id: id, name: 'Nhóm $id', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', myBalance: balance);

void main() {
  test('cần nhận = tổng dương, bạn nợ = tổng âm (số dương), tổng = cộng có dấu', () {
    final s = summarizeBalances([group('a', '1000000'), group('b', '-300000'), group('c', '-150000'), group('d', '0')])!;

    expect(s.receivable, BigInt.from(1000000));
    expect(s.payable, BigInt.from(450000));
    expect(s.net, BigInt.from(550000));
  });

  test('chưa ở nhóm nào → mọi số bằng 0', () {
    final s = summarizeBalances([])!;

    expect([s.net, s.receivable, s.payable], [BigInt.zero, BigInt.zero, BigInt.zero]);
  });

  test('có nhóm thiếu myBalance → null, không đoán số', () {
    expect(summarizeBalances([group('a', '100000'), group('b', null)]), isNull);
  });
}
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `cd mobile && flutter test -j 1 test/features/home/balance_summary_test.dart`
Expected: FAIL — lỗi biên dịch: file `balance_summary.dart` chưa có.

- [ ] **Step 3: Tạo `balance_summary.dart`**

```dart
import '../../groups/data/groups_service.dart';

/// Ba con số trên thẻ số dư Home (spec 2026-11-14 Mục 3). [payable] là số dương.
class BalanceSummary {
  const BalanceSummary({required this.net, required this.receivable, required this.payable});

  /// Tổng số dư = cần nhận − bạn nợ. Chỉ để tham khảo: tiền giữa các nhóm không bù trừ cho nhau.
  final BigInt net;
  final BigInt receivable;
  final BigInt payable;
}

/// `null` khi có nhóm chưa có `myBalance` (máy chủ cũ) — hiện "—" thay vì đoán số.
BalanceSummary? summarizeBalances(List<GroupSummary> groups) {
  var receivable = BigInt.zero;
  var payable = BigInt.zero;
  for (final group in groups) {
    final raw = group.myBalance;
    if (raw == null) return null;
    final value = BigInt.parse(raw);
    if (value.isNegative) {
      payable -= value;
    } else {
      receivable += value;
    }
  }
  return BalanceSummary(net: receivable - payable, receivable: receivable, payable: payable);
}
```

- [ ] **Step 4: Chạy test, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/home/balance_summary_test.dart`
Expected: PASS, 3 test.

- [ ] **Step 5: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/home/domain/balance_summary.dart mobile/test/features/home/balance_summary_test.dart
git commit -m "feat(mobile): tính số dư tổng cho Home từ số dư từng nhóm"
```

---

### Task 6: Mobile — nối màn Home với dữ liệu thật

**Files:**
- Modify: `mobile/lib/features/home/presentation/home_screen.dart`
- Create: `mobile/test/features/home/home_screen_test.dart`

**Interfaces:**
- Consumes: `summarizeBalances`, `BalanceSummary` (Task 5); `AppRoute.payables` (Task 4); `userProfileNotifierProvider` (`features/profile/presentation/user_profile_notifier.dart`); `myGroupsProvider`, `myGroupsOpenRefreshProvider`, `outboxSnapshotProvider` (`core/offline/cache/offline_providers.dart`); `connectivityStateProvider`; `formatVndSigned`; `Shimmer`, `SkeletonBox` (`core/widgets/shimmer.dart`).
- Produces: không có gì cho task khác.

- [ ] **Step 1: Viết test thất bại — tạo `home_screen_test.dart`**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expense/core/offline/cache/network_status.dart';
import 'package:group_expense/core/offline/cache/offline_providers.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/router/app_router.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/home/presentation/home_screen.dart';
import 'package:group_expense/features/notifications/presentation/unread_count_provider.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';

class _Profile extends UserProfileNotifier {
  @override
  Future<UserProfile> build() async => const UserProfile(id: 'u1', name: 'Hoài', email: 'hoai@example.com');
}

GroupSummary group(String id, String? balance) =>
    GroupSummary(id: id, name: 'Nhóm $id', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', myBalance: balance);

OutboxOp op(String id) => OutboxOp(
      localId: id,
      op: OutboxOp.createExpense,
      groupId: 'g1',
      ownerUserId: 'u1',
      createdAt: DateTime.utc(2026),
      body: const {},
      preview: const {},
    );

Future<void> _pump(
  WidgetTester tester, {
  List<GroupSummary> groups = const [],
  ConnectivityState connectivity = ConnectivityState.online,
  OutboxSnapshot snapshot = const OutboxSnapshot(pending: [], dead: [], sendingIds: <String>{}),
}) async {
  final router = GoRouter(routes: [
    GoRoute(path: AppRoute.home, builder: (_, __) => const HomeScreen()),
    GoRoute(path: AppRoute.payables, builder: (_, __) => const Scaffold(body: Text('MÀN BẠN CẦN TRẢ'))),
    GoRoute(path: AppRoute.syncStatus, builder: (_, __) => const Scaffold(body: Text('MÀN ĐỒNG BỘ'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      userProfileNotifierProvider.overrideWith(_Profile.new),
      myGroupsProvider.overrideWith((ref) => Stream.value(groups)),
      myGroupsOpenRefreshProvider.overrideWith((ref) async {}),
      outboxSnapshotProvider.overrideWith((ref) => Stream.value(snapshot)),
      connectivityStateProvider.overrideWithValue(connectivity),
      unreadCountProvider.overrideWith((ref) async => 0),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('đầu trang hiện tên thật, không còn thanh tab', (tester) async {
    await _pump(tester);

    expect(find.text('Hoài'), findsOneWidget);
    expect(find.text('Nguyễn T.Hoài'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('thẻ số dư cộng từ myBalance của các nhóm', (tester) async {
    await _pump(tester, groups: [group('a', '1000000'), group('b', '-300000'), group('c', '-150000')]);

    expect(find.text('+550.000 đ'), findsOneWidget);
    expect(find.text('+1.000.000 đ'), findsOneWidget);
    expect(find.text('-450.000 đ'), findsOneWidget);
  });

  testWidgets('tổng bằng 0 → Đã cân bằng', (tester) async {
    await _pump(tester, groups: [group('a', '100000'), group('b', '-100000')]);

    expect(find.text('Đã cân bằng'), findsOneWidget);
  });

  testWidgets('có nhóm thiếu myBalance → ba số hiện "—"', (tester) async {
    await _pump(tester, groups: [group('a', '100000'), group('b', null)]);

    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('nhãn đồng bộ: Đã đồng bộ, bấm mở màn Trạng thái đồng bộ', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Đã đồng bộ'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN ĐỒNG BỘ'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: thay đổi chờ gửi', (tester) async {
    await _pump(tester, snapshot: OutboxSnapshot(pending: [op('1'), op('2')], dead: const [], sendingIds: const {}));

    expect(find.text('2 chờ đồng bộ'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: thay đổi cần xử lý thắng thay đổi chờ gửi', (tester) async {
    await _pump(tester, snapshot: OutboxSnapshot(pending: [op('1')], dead: [op('2')], sendingIds: const {}));

    expect(find.text('1 cần xử lý'), findsOneWidget);
  });

  testWidgets('nhãn đồng bộ: ngoại tuyến thắng mọi trạng thái', (tester) async {
    await _pump(
      tester,
      connectivity: ConnectivityState.deviceOffline,
      snapshot: OutboxSnapshot(pending: [op('1')], dead: const [], sendingIds: const {}),
    );

    expect(find.text('Ngoại tuyến'), findsOneWidget);
  });

  testWidgets('bấm nút Thanh toán mở màn Bạn cần trả', (tester) async {
    await _pump(tester);

    await tester.ensureVisible(find.text('Thanh toán'));
    await tester.tap(find.text('Thanh toán'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN BẠN CẦN TRẢ'), findsOneWidget);
  });

  testWidgets('bấm ô Bạn nợ mở màn Bạn cần trả', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Bạn nợ'));
    await tester.pumpAndSettle();

    expect(find.text('MÀN BẠN CẦN TRẢ'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

Run: `cd mobile && flutter test -j 1 test/features/home/home_screen_test.dart`
Expected: FAIL — `find.text('Hoài')` không thấy (tên đang gán cứng), `TabBar` vẫn còn, các số dư sai.

- [ ] **Step 3: Sửa import đầu `home_screen.dart`**

Thêm (giữ các import cũ):

```dart
import '../../../core/offline/cache/network_status.dart';
import '../../profile/presentation/user_profile_notifier.dart';
import '../domain/balance_summary.dart';
```

- [ ] **Step 4: Bỏ `TabController`**

Thay khối từ `class _HomeScreenState …` tới hết `dispose()`:

```dart
class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
```

bằng:

```dart
class _HomeScreenState extends ConsumerState<HomeScreen> {
```

Trong `build`, xoá dòng `_buildTabBar(context),`. Xoá nguyên hàm `_buildTabBar` (khối `// ─── Tab Bar ───` tới hết hàm). Sửa doc comment của class `HomeScreen`: bỏ dòng `/// Dữ liệu fix cứng tạm thời, sẽ thay bằng API khi có.`

- [ ] **Step 5: Thay `_buildHeader`**

```dart
  Widget _buildHeader(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = ref.watch(userProfileNotifierProvider).value;
    final name = profile?.name ?? '';
    final avatarUrl = profile?.avatarUrl;
    final hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: colorScheme.primaryContainer,
            backgroundImage: hasAvatar ? NetworkImage(avatarUrl) : null,
            child: hasAvatar
                ? null
                : Text(
                    name.isEmpty ? '?' : name[0].toUpperCase(),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: profile == null
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: Shimmer(child: SkeletonBox(width: 140, height: 18)),
                  )
                : Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
          ),
          // Chuông thông báo — huy hiệu số chưa đọc, bấm mở hộp thư
          const NotificationBell(),
        ],
      ),
    );
  }
```

- [ ] **Step 6: Thay `_buildBalanceCard` và `_buildBalanceDetail`**

```dart
  Widget _buildBalanceCard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hidden = ref.watch(amountsHiddenProvider);
    final groups = ref.watch(myGroupsProvider).value;
    final summary = groups == null ? null : summarizeBalances(groups);
    // null = danh sách nhóm chưa tải xong (khung shimmer); '—' = có nhóm chưa có số dư, không đoán số.
    String? show(BigInt Function(BalanceSummary s) pick) =>
        groups == null ? null : summary == null ? '—' : formatVndSigned(pick(summary).toString());
    const green = Color(0xFF2E7D32);
    const red = Color(0xFFEF4444);
    final net = summary?.net;
    final netColor = net == null || net == BigInt.zero
        ? colorScheme.onSurfaceVariant
        : net.isNegative
            ? red
            : green;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'Tổng số dư của bạn',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    AmountVisibilityButton(color: colorScheme.onSurfaceVariant, size: 18),
                  ],
                ),
                const _SyncBadge(),
              ],
            ),
            const SizedBox(height: 12),
            _amount(
              show((s) => s.net),
              hidden: hidden,
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: netColor),
              skeletonWidth: 160,
              skeletonHeight: 32,
            ),
            if (net == BigInt.zero)
              Text('Đã cân bằng', style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Divider(color: colorScheme.outlineVariant, height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildBalanceDetail(
                    context,
                    icon: Icons.arrow_downward_rounded,
                    iconColor: green,
                    iconBgColor: const Color(0xFFE8F5E9),
                    label: 'Cần nhận',
                    amount: show((s) => s.receivable),
                    amountColor: green,
                    hidden: hidden,
                  ),
                ),
                Container(
                  width: 1,
                  height: 50,
                  color: colorScheme.outlineVariant,
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.push(AppRoute.payables),
                    child: _buildBalanceDetail(
                      context,
                      icon: Icons.arrow_upward_rounded,
                      iconColor: red,
                      iconBgColor: const Color(0xFFFEE2E2),
                      label: 'Bạn nợ',
                      amount: show((s) => -s.payable),
                      amountColor: red,
                      hidden: hidden,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Số tiền đã che theo nút ẩn số; [text] null (đang tải) thì hiện khung shimmer cùng cỡ.
  Widget _amount(
    String? text, {
    required bool hidden,
    required TextStyle style,
    double skeletonWidth = 80,
    double skeletonHeight = 15,
  }) =>
      text == null
          ? Shimmer(child: SkeletonBox(width: skeletonWidth, height: skeletonHeight))
          : Text(maskAmount(text, hidden: hidden), style: style);

  Widget _buildBalanceDetail(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String label,
    required String? amount,
    required Color amountColor,
    required bool hidden,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                _amount(
                  amount,
                  hidden: hidden,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: amountColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
```

- [ ] **Step 7: Nút Thanh toán**

Trong `_buildQuickActions`, ở nút `label: 'Thanh toán'`, thay `onTap: () {},` bằng:

```dart
                onTap: () => context.push(AppRoute.payables),
```

- [ ] **Step 8: Thêm `_SyncBadge` vào cuối file** (sau dấu `}` đóng `_HomeScreenState`)

```dart
/// Nhãn đồng bộ trên thẻ số dư (spec 2026-11-14 Mục 5.3): ngoại tuyến → cần xử lý → chờ gửi → đã đồng bộ.
/// Bấm mở màn Trạng thái đồng bộ.
class _SyncBadge extends ConsumerWidget {
  const _SyncBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final offline = ref.watch(connectivityStateProvider) != ConnectivityState.online;
    final snapshot = ref.watch(outboxSnapshotProvider).value;
    final urgent = snapshot?.needsAction.length ?? 0;
    final waiting = snapshot?.total ?? 0;
    final (icon, label, fg, bg) = offline
        ? (Icons.cloud_off_rounded, 'Ngoại tuyến', scheme.onSurfaceVariant, scheme.surfaceContainerHighest)
        : urgent > 0
            ? (Icons.sync_problem_rounded, '$urgent cần xử lý', const Color(0xFFB91C1C), const Color(0xFFFEE2E2))
            : waiting > 0
                ? (Icons.sync_rounded, '$waiting chờ đồng bộ', const Color(0xFFB45309), const Color(0xFFFEF3C7))
                : (Icons.check_circle, 'Đã đồng bộ', const Color(0xFF2E7D32), const Color(0xFFE8F5E9));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push(AppRoute.syncStatus),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 14),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 9: Chạy test, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/home/home_screen_test.dart`
Expected: PASS, 10 test. Nếu `pumpAndSettle` hết giờ: có widget đang chạy animation vô hạn (Shimmer) — kiểm lại rằng `_Profile` và `myGroupsProvider` đều trả dữ liệu, không để khung shimmer.

- [ ] **Step 10: Analyzer**

Run: `cd mobile && flutter analyze lib/features/home test/features/home`
Expected: `No issues found!` (Nếu báo import thừa — ví dụ `formatters.dart` vẫn dùng cho `formatVndCompactSigned`, giữ nguyên; xoá import nào analyzer báo `unused_import`.)

- [ ] **Step 11: Commit (hỏi người dùng trước)**

```bash
git add mobile/lib/features/home/presentation/home_screen.dart mobile/test/features/home/home_screen_test.dart
git commit -m "feat(mobile): Home hiện tên, số dư, trạng thái đồng bộ thật; nút Thanh toán mở Bạn cần trả"
```

---

### Task 7: Kiểm tra toàn bộ

**Files:** không đổi file nào (trừ khi có test hỏng cần sửa).

- [ ] **Step 1: Toàn bộ unit test backend**

Run: `cd backend && npx jest`
Expected: mọi test PASS.

- [ ] **Step 2: Toàn bộ test mobile (tuần tự)**

Run: `cd mobile && flutter test -j 1`
Expected: mọi test PASS. Test nào hỏng vì đổi Home/route: đọc lỗi, sửa đúng chỗ, chạy lại.

- [ ] **Step 3: Analyzer toàn app**

Run: `cd mobile && flutter analyze`
Expected: không có lỗi mới so với trước khi bắt đầu.

- [ ] **Step 4: Chạy app thật (tuỳ chọn, nếu có thiết bị/giả lập)**

Đăng nhập tài khoản đang nợ ở ít nhất một nhóm → Home hiện tên thật, ba số khớp tổng `myBalance` các thẻ nhóm, ô *Bạn nợ* bằng dòng "Tổng …" ở màn Bạn cần trả; bấm một dòng → mở đúng màn Kế hoạch thanh toán của nhóm đó.

- [ ] **Step 5: Báo kết quả cho người dùng** — kèm số test đã chạy, mọi bước bị bỏ qua (ví dụ không có thiết bị để chạy app thật) và lý do.
