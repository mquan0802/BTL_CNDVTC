# G1-3 · Nhóm và thành viên — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Xây dựng module `groups` (backend NestJS): tạo/sửa/xem nhóm chi tiêu, quản lý tư cách thành viên (thêm/xóa), lưu trữ/bỏ lưu trữ nhóm, và một guard kiểm quyền theo vai trò nhóm mà các module sau (G1-4..G1-7) sẽ tái sử dụng.

**Architecture:** Module NestJS chuẩn (entity → service → controller) map thẳng vào hai bảng đã có migration (`groups`, `group_members`). Một guard `GroupMembershipGuard` đọc `:id` từ URL, nạp tư cách thành viên qua `GroupsService.getMembership`, gắn vào request; decorator `@RequireRole('OWNER')` thu hẹp thêm xuống chỉ chủ nhóm. Vòng phụ thuộc với module số dư (G1-5) được gỡ bằng interface `BalanceChecker` tiêm qua DI token, cài đặt tạm `NoopBalanceChecker` luôn hợp lệ — G1-5 sẽ thay provider thật mà không cần sửa module `groups`.

**Tech Stack:** NestJS 10, TypeORM (Postgres, migration đã có sẵn), class-validator/class-transformer, Jest (ts-jest) cho unit test — theo đúng những gì `users`/`auth` module đang dùng.

**Spec:**
- `docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md` (Mục 3, 4 QĐ-1..7, 5, 10 QT-07/08/09)
- `docs/superpowers/specs/schema.md` (Mục 4.5 `groups`, 4.6 `group_members`)
- `docs/superpowers/plans/2026-09-02-dot-1-xuong-song-cong-no.md` dòng 137-195 (đặc tả gói G1-3)
- Quyết định đã chốt qua brainstorming: bỏ trường `type` (không có cột trong schema); thêm lại thành viên cũ tạo bản ghi `group_member` mới; OWNER không tự xóa mình khỏi nhóm (403).

## Global Constraints

- QT-07: Không thể rời nhóm khi số dư của mình khác 0 (thực thi thật ở G1-5, G1-3 chỉ tiêm interface).
- QT-08: Không thể xóa thành viên khỏi nhóm khi số dư của họ khác 0.
- QT-09: Không thể xóa nhóm; chỉ lưu trữ, và chỉ khi mọi số dư đều bằng 0. Nhóm đã lưu trữ là chỉ-đọc; chủ nhóm bỏ lưu trữ được bất kỳ lúc nào.
- `group_members` có `id` riêng, không dùng khóa chính ghép — mọi tính toán tài chính sau này tham chiếu bản ghi này chứ không tham chiếu thẳng `users`.
- Không có endpoint `DELETE /groups/:id` — nhóm không bao giờ bị xóa vĩnh viễn (QT-09).
- Không thuộc gói này: mời qua QR/deep link (G2-2), chuyển quyền chủ nhóm và rời nhóm (G2-6), nhãn nhóm (G2-3), tải ảnh lên object storage (đã có sẵn ở `upload` module, dùng `POST /upload/image`).

---

## File Structure

```
backend/src/modules/groups/
  entities/
    group.entity.ts
    group-member.entity.ts
  interfaces/
    group.interface.ts          # GroupSummary, GroupDetail, GroupMemberSummary
    balance-checker.interface.ts # BalanceChecker + token BALANCE_CHECKER
    index.ts
  constants/
    group-error-code.constant.ts
  dto/
    create-group.dto.ts
    update-group.dto.ts
    add-member.dto.ts
    group-response.dto.ts
  providers/
    noop-balance-checker.provider.ts
    noop-balance-checker.provider.spec.ts
  decorators/
    require-role.decorator.ts
    current-membership.decorator.ts
  guards/
    group-membership.guard.ts
    group-membership.guard.spec.ts
  groups.service.ts
  groups.service.spec.ts
  groups.controller.ts
  groups.module.ts

backend/src/app.module.ts        # modified — đăng ký GroupsModule
```

---

### Task 1: Entities, DTOs và interfaces (scaffolding)

**Files:**
- Create: `backend/src/modules/groups/entities/group.entity.ts`
- Create: `backend/src/modules/groups/entities/group-member.entity.ts`
- Create: `backend/src/modules/groups/interfaces/group.interface.ts`
- Create: `backend/src/modules/groups/interfaces/index.ts`
- Create: `backend/src/modules/groups/dto/create-group.dto.ts`
- Create: `backend/src/modules/groups/dto/update-group.dto.ts`
- Create: `backend/src/modules/groups/dto/add-member.dto.ts`
- Create: `backend/src/modules/groups/dto/group-response.dto.ts`

**Interfaces:**
- Produces: `GroupEntity` (`id, name, avatarUrl, status: 'ACTIVE'|'ARCHIVED', createdBy, createdAt, updatedAt`), `GroupMemberEntity` (`id, groupId, userId, role: 'OWNER'|'MEMBER', joinedAt, leftAt: Date|null`), `GroupSummary`, `GroupDetail`, `GroupMemberSummary` — dùng bởi mọi task sau.

Đây là scaffolding thuần túy (không có logic rẽ nhánh), nên không viết test riêng — `ValidationPipe` toàn cục (`whitelist: true, forbidNonWhitelisted: true`, khai báo ở `backend/src/main.ts`) đã tự động áp dụng cho mọi DTO, không cần test lặp lại việc đó ở từng DTO.

- [ ] **Step 1: Tạo entity `GroupEntity`**

```ts
// backend/src/modules/groups/entities/group.entity.ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

/**
 * Entity cho bảng `groups`.
 * Schema gốc: migration 1757700005000-CreateGroups.ts
 * Mô tả đầy đủ: schema.md Mục 4.5
 */
@Entity('groups')
export class GroupEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 150 })
  name: string;

  @Column({ name: 'avatar_url', type: 'text', nullable: true })
  avatarUrl: string | null;

  @Column({ type: 'varchar', length: 20, default: 'ACTIVE' })
  status: 'ACTIVE' | 'ARCHIVED';

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
```

- [ ] **Step 2: Tạo entity `GroupMemberEntity`**

```ts
// backend/src/modules/groups/entities/group-member.entity.ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Entity cho bảng `group_members`.
 * Schema gốc: migration 1757700006000-CreateGroupMembers.ts
 * Mô tả đầy đủ: schema.md Mục 4.6
 *
 * `leftAt = null` nghĩa là thành viên đang hoạt động. Người rời rồi được
 * mời lại tạo dòng mới, không tái dùng dòng cũ (Mục 5, 7.12).
 */
@Entity('group_members')
export class GroupMemberEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 20, default: 'MEMBER' })
  role: 'OWNER' | 'MEMBER';

  @CreateDateColumn({ name: 'joined_at', type: 'timestamptz' })
  joinedAt: Date;

  @Column({ name: 'left_at', type: 'timestamptz', nullable: true })
  leftAt: Date | null;
}
```

- [ ] **Step 3: Tạo interface nội bộ**

```ts
// backend/src/modules/groups/interfaces/group.interface.ts
export interface GroupMemberSummary {
  id: string;
  userId: string;
  displayName: string;
  avatarUrl: string | null;
  role: 'OWNER' | 'MEMBER';
  joinedAt: Date;
}

export interface GroupSummary {
  id: string;
  name: string;
  avatarUrl: string | null;
  status: 'ACTIVE' | 'ARCHIVED';
  myRole: 'OWNER' | 'MEMBER';
}

export interface GroupDetail extends GroupSummary {
  members: GroupMemberSummary[];
}
```

```ts
// backend/src/modules/groups/interfaces/index.ts
export * from './group.interface';
```

- [ ] **Step 4: Tạo DTO tạo/sửa nhóm và thêm thành viên**

```ts
// backend/src/modules/groups/dto/create-group.dto.ts
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsOptional, IsString, IsUrl, MaxLength, MinLength } from 'class-validator';

export class CreateGroupDto {
  @ApiProperty({ example: 'Du lịch Đà Lạt', minLength: 1, maxLength: 150 })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : (value as unknown)))
  @IsString()
  @MinLength(1)
  @MaxLength(150)
  name: string;

  @ApiPropertyOptional({ example: 'https://example.com/group.png' })
  @IsOptional()
  @IsUrl({ require_protocol: true })
  avatarUrl?: string;
}
```

```ts
// backend/src/modules/groups/dto/update-group.dto.ts
import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsOptional, IsString, IsUrl, MaxLength, MinLength } from 'class-validator';

export class UpdateGroupDto {
  @ApiPropertyOptional({ example: 'Du lịch Đà Lạt', minLength: 1, maxLength: 150 })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : (value as unknown)))
  @IsOptional()
  @IsString()
  @MinLength(1)
  @MaxLength(150)
  name?: string;

  @ApiPropertyOptional({ example: 'https://example.com/group.png' })
  @IsOptional()
  @IsUrl({ require_protocol: true })
  avatarUrl?: string;
}
```

```ts
// backend/src/modules/groups/dto/add-member.dto.ts
import { ApiProperty } from '@nestjs/swagger';
import { IsUUID } from 'class-validator';

export class AddMemberDto {
  @ApiProperty({ format: 'uuid' })
  @IsUUID()
  userId: string;
}
```

- [ ] **Step 5: Tạo response DTO**

```ts
// backend/src/modules/groups/dto/group-response.dto.ts
import { ApiProperty } from '@nestjs/swagger';

export class GroupMemberResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() userId: string;
  @ApiProperty() displayName: string;
  @ApiProperty({ nullable: true }) avatarUrl: string | null;
  @ApiProperty({ enum: ['OWNER', 'MEMBER'] }) role: 'OWNER' | 'MEMBER';
  @ApiProperty() joinedAt: Date;
}

export class GroupSummaryResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() name: string;
  @ApiProperty({ nullable: true }) avatarUrl: string | null;
  @ApiProperty({ enum: ['ACTIVE', 'ARCHIVED'] }) status: 'ACTIVE' | 'ARCHIVED';
  @ApiProperty({ enum: ['OWNER', 'MEMBER'] }) myRole: 'OWNER' | 'MEMBER';
}

export class GroupDetailResponseDto extends GroupSummaryResponseDto {
  @ApiProperty({ type: [GroupMemberResponseDto] })
  members: GroupMemberResponseDto[];
}
```

- [ ] **Step 6: Build để chắc chắn mọi thứ compile**

Run: `npm run build`
Expected: build thành công, không lỗi TypeScript.

- [ ] **Step 7: Commit**

```bash
git add backend/src/modules/groups/entities backend/src/modules/groups/interfaces backend/src/modules/groups/dto
git commit -m "feat(groups): add entities, DTOs and interfaces for G1-3"
```

---

### Task 2: `BalanceChecker` interface tạm và error codes

**Files:**
- Create: `backend/src/modules/groups/interfaces/balance-checker.interface.ts`
- Modify: `backend/src/modules/groups/interfaces/index.ts`
- Create: `backend/src/modules/groups/constants/group-error-code.constant.ts`
- Create: `backend/src/modules/groups/providers/noop-balance-checker.provider.ts`
- Test: `backend/src/modules/groups/providers/noop-balance-checker.provider.spec.ts`

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces: `BalanceChecker` interface, `BALANCE_CHECKER` DI token, `NoopBalanceChecker` class, `GroupErrorCode` const — dùng ở Task 4 (`GroupsService`) và Task 6 (`GroupsModule`).

- [ ] **Step 1: Viết test cho `NoopBalanceChecker`**

```ts
// backend/src/modules/groups/providers/noop-balance-checker.provider.spec.ts
import { NoopBalanceChecker } from './noop-balance-checker.provider';

describe('NoopBalanceChecker', () => {
  it('never throws — temporary stand-in until G1-5 replaces it', async () => {
    const checker = new NoopBalanceChecker();

    await expect(checker.assertAllZero('group-1')).resolves.toBeUndefined();
    await expect(checker.assertMemberZero('group-1', 'member-1')).resolves.toBeUndefined();
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận fail vì file nguồn chưa tồn tại**

Run: `npx jest noop-balance-checker.provider.spec -verbose`
Expected: FAIL — không tìm thấy module `./noop-balance-checker.provider`.

- [ ] **Step 3: Tạo interface `BalanceChecker` và cài đặt tạm**

```ts
// backend/src/modules/groups/interfaces/balance-checker.interface.ts
/**
 * Phá vòng phụ thuộc G1-3 ↔ G1-5: G1-3 cần biết số dư để thực thi QT-07/08/09,
 * nhưng số dư (G1-5) lại cần danh sách thành viên (G1-3). G1-3 chỉ khai
 * interface và tiêm một cài đặt giả; G1-5 thay provider thật khi xong.
 */
export interface BalanceChecker {
  /** Ném lỗi nếu bất kỳ thành viên nào trong nhóm còn số dư khác 0 (QT-09). */
  assertAllZero(groupId: string): Promise<void>;
  /** Ném lỗi nếu thành viên này còn số dư khác 0 (QT-07, QT-08). */
  assertMemberZero(groupId: string, memberId: string): Promise<void>;
}

export const BALANCE_CHECKER = Symbol('BALANCE_CHECKER');
```

```ts
// backend/src/modules/groups/interfaces/index.ts
export * from './group.interface';
export * from './balance-checker.interface';
```

```ts
// backend/src/modules/groups/providers/noop-balance-checker.provider.ts
import { Injectable } from '@nestjs/common';
import { BalanceChecker } from '../interfaces/balance-checker.interface';

/**
 * TODO(G1-5): thay bằng cài đặt thật khi module `balances` xong — cài đặt
 * này luôn coi số dư hợp lệ nên KHÔNG được dùng sau khi G1-5 hoàn thành.
 */
@Injectable()
export class NoopBalanceChecker implements BalanceChecker {
  async assertAllZero(): Promise<void> {}
  async assertMemberZero(): Promise<void> {}
}
```

- [ ] **Step 4: Chạy lại test, xác nhận pass**

Run: `npx jest noop-balance-checker.provider.spec -verbose`
Expected: PASS

- [ ] **Step 5: Tạo mã lỗi nghiệp vụ dùng chung cho module**

```ts
// backend/src/modules/groups/constants/group-error-code.constant.ts
export const GroupErrorCode = {
  GROUP_ARCHIVED: 'GROUP_ARCHIVED',
  ALREADY_MEMBER: 'ALREADY_MEMBER',
  OWNER_CANNOT_REMOVE_SELF: 'OWNER_CANNOT_REMOVE_SELF'
} as const;
```

- [ ] **Step 6: Commit**

```bash
git add backend/src/modules/groups/interfaces backend/src/modules/groups/providers backend/src/modules/groups/constants
git commit -m "feat(groups): add BalanceChecker interface with a temporary noop implementation"
```

---

### Task 3: `GroupsService` — tạo, xem nhóm, và interface công khai cho module khác

**Files:**
- Create: `backend/src/modules/groups/groups.service.ts`
- Test: `backend/src/modules/groups/groups.service.spec.ts`

**Interfaces:**
- Consumes: `GroupEntity`, `GroupMemberEntity` (Task 1); `BalanceChecker`, `BALANCE_CHECKER`, `GroupErrorCode` (Task 2); `UsersService.findByIds(ids: string[]): Promise<UserSummary[]>` (đã có ở `backend/src/modules/users/users.service.ts:58`, `UserSummary = { id, displayName, avatarUrl }`).
- Produces (dùng ở Task 4, 5, 6 và các module G1-4..G1-7 sau này):
  - `getActiveMembers(groupId: string): Promise<GroupMemberEntity[]>`
  - `getMembership(groupId: string, userId: string): Promise<GroupMemberEntity | null>`
  - `assertGroupWritable(groupId: string): Promise<void>`
  - `createGroup(ownerId: string, dto: CreateGroupDto): Promise<GroupDetail>`
  - `listMyGroups(userId: string): Promise<GroupSummary[]>`
  - `getGroupDetail(groupId: string, myRole: 'OWNER' | 'MEMBER'): Promise<GroupDetail>`

- [ ] **Step 1: Viết test cho các hàm đọc và interface công khai**

```ts
// backend/src/modules/groups/groups.service.spec.ts
import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { UsersService } from '../users/users.service';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { BalanceChecker } from './interfaces/balance-checker.interface';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupsService } from './groups.service';

function makeGroup(overrides: Partial<GroupEntity> = {}): GroupEntity {
  return Object.assign(new GroupEntity(), {
    id: 'group-1',
    name: 'Du lịch Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE' as const,
    createdBy: 'user-1',
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

function makeMember(overrides: Partial<GroupMemberEntity> = {}): GroupMemberEntity {
  return Object.assign(new GroupMemberEntity(), {
    id: 'member-1',
    groupId: 'group-1',
    userId: 'user-1',
    role: 'OWNER' as const,
    joinedAt: new Date('2026-01-01T00:00:00.000Z'),
    leftAt: null,
    ...overrides
  });
}

describe('GroupsService', () => {
  let service: GroupsService;
  let groupRepo: jest.Mocked<Repository<GroupEntity>>;
  let memberRepo: jest.Mocked<Repository<GroupMemberEntity>>;
  let usersService: jest.Mocked<Pick<UsersService, 'findByIds'>>;
  let balanceChecker: jest.Mocked<BalanceChecker>;

  beforeEach(() => {
    groupRepo = {
      create: jest.fn((data) => Object.assign(new GroupEntity(), data)),
      save: jest.fn(),
      findOne: jest.fn(),
      findBy: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupEntity>>;
    memberRepo = {
      create: jest.fn((data) => Object.assign(new GroupMemberEntity(), data)),
      save: jest.fn(),
      findOne: jest.fn(),
      find: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupMemberEntity>>;
    usersService = { findByIds: jest.fn() };
    balanceChecker = { assertAllZero: jest.fn(), assertMemberZero: jest.fn() };

    service = new GroupsService(
      groupRepo,
      memberRepo,
      usersService as unknown as UsersService,
      balanceChecker
    );
  });

  afterEach(() => jest.restoreAllMocks());

  describe('createGroup', () => {
    it('creates the group and an OWNER membership for the creator', async () => {
      const group = makeGroup();
      groupRepo.save.mockResolvedValue(group);
      groupRepo.findOne.mockResolvedValue(group);
      memberRepo.save.mockResolvedValue(makeMember());
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.createGroup('user-1', { name: 'Du lịch Đà Lạt' });

      expect(memberRepo.create).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', userId: 'user-1', role: 'OWNER' })
      );
      expect(result.myRole).toBe('OWNER');
      expect(result.members).toHaveLength(1);
    });
  });

  describe('listMyGroups', () => {
    it('returns only groups the user is currently an active member of', async () => {
      memberRepo.find.mockResolvedValue([makeMember({ groupId: 'group-1', role: 'MEMBER' })]);
      groupRepo.findBy.mockResolvedValue([makeGroup()]);

      const result = await service.listMyGroups('user-1');

      expect(memberRepo.find).toHaveBeenCalledWith(expect.objectContaining({ where: expect.anything() }));
      expect(result).toEqual([
        { id: 'group-1', name: 'Du lịch Đà Lạt', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER' }
      ]);
    });

    it('returns an empty list without querying groups when the user has no active membership', async () => {
      memberRepo.find.mockResolvedValue([]);

      const result = await service.listMyGroups('user-1');

      expect(result).toEqual([]);
      expect(groupRepo.findBy).not.toHaveBeenCalled();
    });
  });

  describe('getGroupDetail', () => {
    it('throws NotFoundException when the group does not exist', async () => {
      groupRepo.findOne.mockResolvedValue(null);

      await expect(service.getGroupDetail('missing-group', 'MEMBER')).rejects.toThrow(NotFoundException);
    });

    it('includes only active members, enriched with display name and avatar', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([
        { id: 'user-1', displayName: 'An', avatarUrl: 'https://example.com/an.png' }
      ]);

      const result = await service.getGroupDetail('group-1', 'OWNER');

      expect(result.members).toEqual([
        {
          id: 'member-1',
          userId: 'user-1',
          displayName: 'An',
          avatarUrl: 'https://example.com/an.png',
          role: 'OWNER',
          joinedAt: makeMember().joinedAt
        }
      ]);
    });
  });

  describe('getActiveMembers', () => {
    it('does not return members who have left the group, but their record still exists', async () => {
      memberRepo.find.mockResolvedValue([makeMember()]);

      const result = await service.getActiveMembers('group-1');

      expect(memberRepo.find).toHaveBeenCalledWith(
        expect.objectContaining({ where: expect.objectContaining({ groupId: 'group-1' }) })
      );
      expect(result).toEqual([makeMember()]);
    });
  });

  describe('getMembership', () => {
    it('returns null for someone who is not an active member', async () => {
      memberRepo.findOne.mockResolvedValue(null);

      const result = await service.getMembership('group-1', 'stranger');

      expect(result).toBeNull();
    });
  });

  describe('assertGroupWritable', () => {
    it('throws a business exception when the group is archived', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ARCHIVED' }));

      await expect(service.assertGroupWritable('group-1')).rejects.toThrow(BusinessException);
    });

    it('resolves without error when the group is active', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ACTIVE' }));

      await expect(service.assertGroupWritable('group-1')).resolves.toBeUndefined();
    });
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận fail vì `groups.service.ts` chưa tồn tại**

Run: `npx jest groups.service.spec -verbose`
Expected: FAIL — không tìm thấy module `./groups.service`.

- [ ] **Step 3: Viết `GroupsService` (phần đọc + interface công khai)**

```ts
// backend/src/modules/groups/groups.service.ts
import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { UsersService } from '../users/users.service';
import { GroupErrorCode } from './constants/group-error-code.constant';
import { CreateGroupDto } from './dto/create-group.dto';
import { UpdateGroupDto } from './dto/update-group.dto';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupEntity } from './entities/group.entity';
import { BALANCE_CHECKER, BalanceChecker } from './interfaces/balance-checker.interface';
import type { GroupDetail, GroupMemberSummary, GroupSummary } from './interfaces';

@Injectable()
export class GroupsService {
  constructor(
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly usersService: UsersService,
    @Inject(BALANCE_CHECKER) private readonly balanceChecker: BalanceChecker
  ) {}

  async createGroup(ownerId: string, dto: CreateGroupDto): Promise<GroupDetail> {
    const group = await this.groupRepo.save(
      this.groupRepo.create({ name: dto.name, avatarUrl: dto.avatarUrl ?? null, createdBy: ownerId })
    );
    await this.memberRepo.save(this.memberRepo.create({ groupId: group.id, userId: ownerId, role: 'OWNER' }));

    return this.getGroupDetail(group.id, 'OWNER');
  }

  async listMyGroups(userId: string): Promise<GroupSummary[]> {
    const memberships = await this.memberRepo.find({ where: { userId, leftAt: IsNull() } });
    if (memberships.length === 0) {
      return [];
    }

    const groups = await this.groupRepo.findBy({ id: In(memberships.map((m) => m.groupId)) });
    const groupsById = new Map(groups.map((g) => [g.id, g]));

    return memberships.flatMap((membership) => {
      const group = groupsById.get(membership.groupId);
      return group ? [this.toSummary(group, membership.role)] : [];
    });
  }

  async getGroupDetail(groupId: string, myRole: 'OWNER' | 'MEMBER'): Promise<GroupDetail> {
    const group = await this.findGroupOrThrow(groupId);
    const activeMembers = await this.getActiveMembers(groupId);
    const users = await this.usersService.findByIds(activeMembers.map((m) => m.userId));
    const usersById = new Map(users.map((u) => [u.id, u]));

    const members: GroupMemberSummary[] = activeMembers.map((member) => {
      const user = usersById.get(member.userId);
      return {
        id: member.id,
        userId: member.userId,
        displayName: user?.displayName ?? '',
        avatarUrl: user?.avatarUrl ?? null,
        role: member.role,
        joinedAt: member.joinedAt
      };
    });

    return { ...this.toSummary(group, myRole), members };
  }

  /** Dùng bởi module khác để nạp danh sách thành viên đang hoạt động. */
  async getActiveMembers(groupId: string): Promise<GroupMemberEntity[]> {
    return this.memberRepo.find({ where: { groupId, leftAt: IsNull() }, order: { joinedAt: 'ASC' } });
  }

  /** Dùng bởi module khác để kiểm quyền: null nếu không phải thành viên đang hoạt động. */
  async getMembership(groupId: string, userId: string): Promise<GroupMemberEntity | null> {
    return this.memberRepo.findOne({ where: { groupId, userId, leftAt: IsNull() } });
  }

  /** Dùng bởi module khác: ném lỗi nếu nhóm đã lưu trữ (chỉ-đọc). */
  async assertGroupWritable(groupId: string): Promise<void> {
    const group = await this.findGroupOrThrow(groupId);
    if (group.status === 'ARCHIVED') {
      throw new BusinessException(GroupErrorCode.GROUP_ARCHIVED, 'Nhóm đã lưu trữ, không thể chỉnh sửa');
    }
  }

  private async findGroupOrThrow(groupId: string): Promise<GroupEntity> {
    const group = await this.groupRepo.findOne({ where: { id: groupId } });
    if (!group) {
      throw new NotFoundException('Không tìm thấy nhóm');
    }
    return group;
  }

  private toSummary(group: GroupEntity, myRole: 'OWNER' | 'MEMBER'): GroupSummary {
    return { id: group.id, name: group.name, avatarUrl: group.avatarUrl, status: group.status, myRole };
  }
}
```

`UpdateGroupDto` được import nhưng chưa dùng ở bước này — dùng ở Task 4, để nguyên import sẽ gây lỗi ESLint `no-unused-vars` nếu chạy lint ngay bây giờ; **xóa dòng `import { UpdateGroupDto } ...` ở bước này**, Task 4 sẽ tự thêm lại khi cần.

- [ ] **Step 4: Chạy lại test, xác nhận pass**

Run: `npx jest groups.service.spec -verbose`
Expected: PASS (7 test hiện có đều xanh)

- [ ] **Step 5: Commit**

```bash
git add backend/src/modules/groups/groups.service.ts backend/src/modules/groups/groups.service.spec.ts
git commit -m "feat(groups): add GroupsService read side and cross-module interface"
```

---

### Task 4: `GroupsService` — sửa nhóm, thêm/xóa thành viên, lưu trữ/bỏ lưu trữ

**Files:**
- Modify: `backend/src/modules/groups/groups.service.ts`
- Modify: `backend/src/modules/groups/groups.service.spec.ts`

**Interfaces:**
- Consumes: mọi thứ từ Task 3, cộng `UpdateGroupDto` (Task 1), `GroupErrorCode.ALREADY_MEMBER` / `.OWNER_CANNOT_REMOVE_SELF` (Task 2).
- Produces (dùng ở Task 6 `GroupsController`):
  - `updateGroup(groupId: string, dto: UpdateGroupDto): Promise<GroupDetail>`
  - `addMember(groupId: string, userId: string): Promise<GroupMemberSummary>`
  - `removeMember(groupId: string, memberId: string, requesterMembershipId: string): Promise<void>`
  - `archiveGroup(groupId: string): Promise<GroupDetail>`
  - `unarchiveGroup(groupId: string): Promise<GroupDetail>`

- [ ] **Step 1: Nối thêm test cho các hàm ghi vào cuối `groups.service.spec.ts`** (trước dấu `});` cuối cùng của `describe('GroupsService', ...)`)

```ts
  describe('updateGroup', () => {
    it('updates the provided fields and keeps the rest unchanged', async () => {
      const group = makeGroup();
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.updateGroup('group-1', { name: 'Tên mới' });

      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ name: 'Tên mới' }));
      expect(result.name).toBe('Tên mới');
    });

    it('rejects edits when the group is archived', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ARCHIVED' }));

      await expect(service.updateGroup('group-1', { name: 'Tên mới' })).rejects.toThrow(BusinessException);
    });
  });

  describe('addMember', () => {
    it('creates a new membership for a user who is not yet an active member', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      const result = await service.addMember('group-1', 'user-2');

      expect(memberRepo.create).toHaveBeenCalledWith({ groupId: 'group-1', userId: 'user-2', role: 'MEMBER' });
      expect(result).toEqual({
        id: 'member-2',
        userId: 'user-2',
        displayName: 'Bình',
        avatarUrl: null,
        role: 'MEMBER',
        joinedAt: makeMember().joinedAt
      });
    });

    it('creates a fresh membership row for someone who had previously left the group', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      // getMembership chỉ tìm bản ghi active (leftAt IS NULL) — người đã rời không có ở đây.
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-3', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2');

      expect(memberRepo.create).toHaveBeenCalledWith({ groupId: 'group-1', userId: 'user-2', role: 'MEMBER' });
    });

    it('rejects adding a user who is already an active member', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(makeMember());

      await expect(service.addMember('group-1', 'user-1')).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('rejects adding a user id that does not exist', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([]);

      await expect(service.addMember('group-1', 'ghost')).rejects.toThrow(NotFoundException);
    });
  });

  describe('removeMember', () => {
    it('rejects removing a member whose balance is not zero', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));
      balanceChecker.assertMemberZero.mockRejectedValue(new BusinessException('MEMBER_HAS_BALANCE', 'còn nợ'));

      await expect(service.removeMember('group-1', 'member-2', 'member-1')).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('marks the member as left once the balance check passes', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      const member = makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' });
      memberRepo.findOne.mockResolvedValue(member);
      balanceChecker.assertMemberZero.mockResolvedValue(undefined);
      memberRepo.save.mockResolvedValue(member);

      await service.removeMember('group-1', 'member-2', 'member-1');

      expect(balanceChecker.assertMemberZero).toHaveBeenCalledWith('group-1', 'member-2');
      expect(memberRepo.save).toHaveBeenCalledWith(expect.objectContaining({ leftAt: expect.any(Date) }));
    });

    it('blocks an OWNER from removing themselves', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(makeMember());

      await expect(service.removeMember('group-1', 'member-1', 'member-1')).rejects.toThrow(BusinessException);
      expect(balanceChecker.assertMemberZero).not.toHaveBeenCalled();
    });

    it('throws NotFoundException when the member is not an active member of this group', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(null);

      await expect(service.removeMember('group-1', 'unknown-member', 'member-1')).rejects.toThrow(
        NotFoundException
      );
    });
  });

  describe('archiveGroup', () => {
    it('rejects archiving when any balance is not zero', async () => {
      balanceChecker.assertAllZero.mockRejectedValue(new BusinessException('GROUP_HAS_BALANCE', 'còn nợ'));

      await expect(service.archiveGroup('group-1')).rejects.toThrow(BusinessException);
      expect(groupRepo.save).not.toHaveBeenCalled();
    });

    it('sets the group to ARCHIVED once every balance is zero', async () => {
      balanceChecker.assertAllZero.mockResolvedValue(undefined);
      const group = makeGroup();
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.archiveGroup('group-1');

      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ARCHIVED' }));
      expect(result.status).toBe('ARCHIVED');
    });
  });

  describe('unarchiveGroup', () => {
    it('sets an archived group back to ACTIVE without checking balances', async () => {
      const group = makeGroup({ status: 'ARCHIVED' });
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.unarchiveGroup('group-1');

      expect(balanceChecker.assertAllZero).not.toHaveBeenCalled();
      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ACTIVE' }));
      expect(result.status).toBe('ACTIVE');
    });
  });
```

- [ ] **Step 2: Chạy test, xác nhận các test mới fail** (hàm chưa tồn tại trên `GroupsService`)

Run: `npx jest groups.service.spec -verbose`
Expected: FAIL trên các `describe` mới thêm — `service.updateGroup is not a function` (và tương tự cho các hàm khác).

- [ ] **Step 3: Thêm các hàm ghi vào `GroupsService`**

Thêm import `UpdateGroupDto` vào đầu file, và bốn hàm sau vào trong class `GroupsService`, ngay dưới `assertGroupWritable`:

```ts
import { UpdateGroupDto } from './dto/update-group.dto';
```

```ts
  async updateGroup(groupId: string, dto: UpdateGroupDto): Promise<GroupDetail> {
    await this.assertGroupWritable(groupId);
    const group = await this.findGroupOrThrow(groupId);

    if (dto.name !== undefined) {
      group.name = dto.name;
    }
    if (dto.avatarUrl !== undefined) {
      group.avatarUrl = dto.avatarUrl;
    }
    await this.groupRepo.save(group);

    return this.getGroupDetail(groupId, 'OWNER');
  }

  async addMember(groupId: string, userId: string): Promise<GroupMemberSummary> {
    await this.assertGroupWritable(groupId);

    const [user] = await this.usersService.findByIds([userId]);
    if (!user) {
      throw new NotFoundException('Không tìm thấy người dùng');
    }

    const existing = await this.getMembership(groupId, userId);
    if (existing) {
      throw new BusinessException(GroupErrorCode.ALREADY_MEMBER, 'Người này đã là thành viên của nhóm');
    }

    const member = await this.memberRepo.save(this.memberRepo.create({ groupId, userId, role: 'MEMBER' }));

    return { id: member.id, userId: member.userId, displayName: user.displayName, avatarUrl: user.avatarUrl, role: member.role, joinedAt: member.joinedAt };
  }

  async removeMember(groupId: string, memberId: string, requesterMembershipId: string): Promise<void> {
    await this.assertGroupWritable(groupId);

    const member = await this.memberRepo.findOne({ where: { id: memberId, groupId, leftAt: IsNull() } });
    if (!member) {
      throw new NotFoundException('Không tìm thấy thành viên đang hoạt động này trong nhóm');
    }
    if (member.id === requesterMembershipId) {
      throw new BusinessException(
        GroupErrorCode.OWNER_CANNOT_REMOVE_SELF,
        'Chủ nhóm không thể tự xóa mình khỏi nhóm — hãy chuyển quyền chủ nhóm trước'
      );
    }

    await this.balanceChecker.assertMemberZero(groupId, memberId);

    member.leftAt = new Date();
    await this.memberRepo.save(member);
  }

  async archiveGroup(groupId: string): Promise<GroupDetail> {
    await this.balanceChecker.assertAllZero(groupId);

    const group = await this.findGroupOrThrow(groupId);
    group.status = 'ARCHIVED';
    await this.groupRepo.save(group);

    return this.getGroupDetail(groupId, 'OWNER');
  }

  async unarchiveGroup(groupId: string): Promise<GroupDetail> {
    const group = await this.findGroupOrThrow(groupId);
    group.status = 'ACTIVE';
    await this.groupRepo.save(group);

    return this.getGroupDetail(groupId, 'OWNER');
  }
```

- [ ] **Step 4: Chạy lại toàn bộ test, xác nhận pass**

Run: `npx jest groups.service.spec -verbose`
Expected: PASS (toàn bộ test trong file, cả Task 3 lẫn Task 4)

- [ ] **Step 5: Commit**

```bash
git add backend/src/modules/groups/groups.service.ts backend/src/modules/groups/groups.service.spec.ts
git commit -m "feat(groups): add update, membership and archive lifecycle to GroupsService"
```

---

### Task 5: `GroupMembershipGuard` và decorator vai trò

**Files:**
- Create: `backend/src/modules/groups/decorators/require-role.decorator.ts`
- Create: `backend/src/modules/groups/decorators/current-membership.decorator.ts`
- Create: `backend/src/modules/groups/guards/group-membership.guard.ts`
- Test: `backend/src/modules/groups/guards/group-membership.guard.spec.ts`

**Interfaces:**
- Consumes: `GroupsService.getMembership` (Task 3), `GroupMemberEntity` (Task 1).
- Produces (dùng ở Task 6): `GroupMembershipGuard`, decorator `@RequireRole('OWNER')`, decorator `@CurrentMembership()`, metadata key `REQUIRE_GROUP_ROLE_KEY`. Guard này cũng sẽ được các module G1-4..G1-7 tái sử dụng sau này.

- [ ] **Step 1: Viết test cho guard**

```ts
// backend/src/modules/groups/guards/group-membership.guard.spec.ts
import { ForbiddenException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { GroupMembershipGuard } from './group-membership.guard';

interface FakeRequest {
  params: { id: string };
  user: { id: string };
  groupMembership?: GroupMemberEntity;
}

function makeContext(request: FakeRequest) {
  return {
    switchToHttp: () => ({ getRequest: () => request }),
    getHandler: () => jest.fn()
  } as unknown as Parameters<GroupMembershipGuard['canActivate']>[0];
}

describe('GroupMembershipGuard', () => {
  let guard: GroupMembershipGuard;
  let groupsService: jest.Mocked<Pick<GroupsService, 'getMembership'>>;
  let reflector: jest.Mocked<Pick<Reflector, 'get'>>;

  beforeEach(() => {
    groupsService = { getMembership: jest.fn() };
    reflector = { get: jest.fn() };
    guard = new GroupMembershipGuard(groupsService as unknown as GroupsService, reflector as unknown as Reflector);
  });

  it('rejects a caller with no active membership in the group', async () => {
    groupsService.getMembership.mockResolvedValue(null);

    await expect(
      guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'stranger' } }))
    ).rejects.toThrow(ForbiddenException);
  });

  it('allows a member when the endpoint requires no specific role', async () => {
    groupsService.getMembership.mockResolvedValue({ id: 'member-1', role: 'MEMBER' } as GroupMemberEntity);
    reflector.get.mockReturnValue(undefined);

    await expect(
      guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'user-1' } }))
    ).resolves.toBe(true);
  });

  it('rejects a MEMBER on an endpoint that requires OWNER', async () => {
    groupsService.getMembership.mockResolvedValue({ id: 'member-1', role: 'MEMBER' } as GroupMemberEntity);
    reflector.get.mockReturnValue('OWNER');

    await expect(
      guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'user-1' } }))
    ).rejects.toThrow(ForbiddenException);
  });

  it('allows an OWNER on an endpoint that requires OWNER and attaches the membership to the request', async () => {
    const membership = { id: 'member-1', role: 'OWNER' } as GroupMemberEntity;
    groupsService.getMembership.mockResolvedValue(membership);
    reflector.get.mockReturnValue('OWNER');
    const request: FakeRequest = { params: { id: 'group-1' }, user: { id: 'user-1' } };

    await expect(guard.canActivate(makeContext(request))).resolves.toBe(true);
    expect(request.groupMembership).toBe(membership);
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận fail vì guard chưa tồn tại**

Run: `npx jest group-membership.guard.spec -verbose`
Expected: FAIL — không tìm thấy module `./group-membership.guard`.

- [ ] **Step 3: Tạo decorator và guard**

```ts
// backend/src/modules/groups/decorators/require-role.decorator.ts
import { SetMetadata } from '@nestjs/common';

export const REQUIRE_GROUP_ROLE_KEY = 'requireGroupRole';

/** Đánh dấu endpoint chỉ OWNER của nhóm mới gọi được. Dùng cùng GroupMembershipGuard. */
export const RequireRole = (role: 'OWNER') => SetMetadata(REQUIRE_GROUP_ROLE_KEY, role);
```

```ts
// backend/src/modules/groups/decorators/current-membership.decorator.ts
import { createParamDecorator, ExecutionContext } from '@nestjs/common';
import { GroupMemberEntity } from '../entities/group-member.entity';

/** Lấy tư cách thành viên hiện tại từ request sau khi đã qua GroupMembershipGuard. */
export const CurrentMembership = createParamDecorator((_data: unknown, ctx: ExecutionContext): GroupMemberEntity => {
  const request = ctx.switchToHttp().getRequest<{ groupMembership: GroupMemberEntity }>();
  return request.groupMembership;
});
```

```ts
// backend/src/modules/groups/guards/group-membership.guard.ts
import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { REQUIRE_GROUP_ROLE_KEY } from '../decorators/require-role.decorator';

interface RequestWithGroupContext {
  user: { id: string };
  params: { id: string };
  groupMembership?: GroupMemberEntity;
}

@Injectable()
export class GroupMembershipGuard implements CanActivate {
  constructor(
    private readonly groupsService: GroupsService,
    private readonly reflector: Reflector
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<RequestWithGroupContext>();
    const groupId = request.params.id;

    const membership = await this.groupsService.getMembership(groupId, request.user.id);
    if (!membership) {
      throw new ForbiddenException('Bạn không phải thành viên của nhóm này');
    }

    const requiredRole = this.reflector.get<'OWNER' | undefined>(REQUIRE_GROUP_ROLE_KEY, context.getHandler());
    if (requiredRole && membership.role !== requiredRole) {
      throw new ForbiddenException('Chỉ chủ nhóm mới thực hiện được thao tác này');
    }

    request.groupMembership = membership;
    return true;
  }
}
```

- [ ] **Step 4: Chạy lại test, xác nhận pass**

Run: `npx jest group-membership.guard.spec -verbose`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/modules/groups/decorators backend/src/modules/groups/guards
git commit -m "feat(groups): add GroupMembershipGuard and role decorator"
```

---

### Task 6: `GroupsController`, `GroupsModule` và đăng ký vào `AppModule`

**Files:**
- Create: `backend/src/modules/groups/groups.controller.ts`
- Create: `backend/src/modules/groups/groups.module.ts`
- Modify: `backend/src/app.module.ts`

**Interfaces:**
- Consumes: tất cả những gì Task 1-5 đã tạo, cộng `CurrentUser` decorator và `JwtAuthGuard` (đã có ở `backend/src/modules/auth`), `UsersModule` (đã có, export `UsersService`).
- Produces: `GroupsController` (8 endpoint theo đặc tả), `GroupsModule` (export `GroupsService` để G1-4..G1-7 import).

Đây là bước lắp ráp thuần túy (route → gọi đúng hàm service đã test ở Task 3-5), không có logic mới nên không cần unit test riêng — xác nhận bằng build và rà lại checklist "Xong khi" cuối task.

- [ ] **Step 1: Tạo `GroupsController`**

```ts
// backend/src/modules/groups/groups.controller.ts
import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CurrentMembership } from './decorators/current-membership.decorator';
import { RequireRole } from './decorators/require-role.decorator';
import { AddMemberDto } from './dto/add-member.dto';
import { CreateGroupDto } from './dto/create-group.dto';
import { GroupDetailResponseDto, GroupMemberResponseDto, GroupSummaryResponseDto } from './dto/group-response.dto';
import { UpdateGroupDto } from './dto/update-group.dto';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsService } from './groups.service';

@ApiTags('groups')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('groups')
export class GroupsController {
  constructor(private readonly groupsService: GroupsService) {}

  @Post()
  @SwaggerDoc({
    summary: 'Tạo nhóm mới',
    bodyType: CreateGroupDto,
    responseType: GroupDetailResponseDto,
    status: 201
  })
  createGroup(@CurrentUser() user: UserEntity, @Body() dto: CreateGroupDto) {
    return this.groupsService.createGroup(user.id, dto);
  }

  @Get()
  @SwaggerDoc({
    summary: 'Danh sách nhóm mình đang tham gia',
    responseType: GroupSummaryResponseDto,
    isArray: true
  })
  listMyGroups(@CurrentUser() user: UserEntity) {
    return this.groupsService.listMyGroups(user.id);
  }

  @Get(':id')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({ summary: 'Chi tiết nhóm', responseType: GroupDetailResponseDto })
  getGroupDetail(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.getGroupDetail(membership.groupId, membership.role);
  }

  @Patch(':id')
  @UseGuards(GroupMembershipGuard)
  @RequireRole('OWNER')
  @SwaggerDoc({ summary: 'Sửa thông tin nhóm', bodyType: UpdateGroupDto, responseType: GroupDetailResponseDto })
  updateGroup(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: UpdateGroupDto) {
    return this.groupsService.updateGroup(membership.groupId, dto);
  }

  @Post(':id/members')
  @UseGuards(GroupMembershipGuard)
  @RequireRole('OWNER')
  @SwaggerDoc({
    summary: 'Thêm thành viên vào nhóm',
    bodyType: AddMemberDto,
    responseType: GroupMemberResponseDto,
    status: 201
  })
  addMember(@CurrentMembership() membership: GroupMemberEntity, @Body() dto: AddMemberDto) {
    return this.groupsService.addMember(membership.groupId, dto.userId);
  }

  @Delete(':id/members/:memberId')
  @UseGuards(GroupMembershipGuard)
  @RequireRole('OWNER')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Xóa thành viên khỏi nhóm', status: 204 })
  removeMember(@CurrentMembership() membership: GroupMemberEntity, @Param('memberId') memberId: string) {
    return this.groupsService.removeMember(membership.groupId, memberId, membership.id);
  }

  @Post(':id/archive')
  @UseGuards(GroupMembershipGuard)
  @RequireRole('OWNER')
  @SwaggerDoc({ summary: 'Lưu trữ nhóm', responseType: GroupDetailResponseDto })
  archiveGroup(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.archiveGroup(membership.groupId);
  }

  @Post(':id/unarchive')
  @UseGuards(GroupMembershipGuard)
  @RequireRole('OWNER')
  @SwaggerDoc({ summary: 'Bỏ lưu trữ nhóm', responseType: GroupDetailResponseDto })
  unarchiveGroup(@CurrentMembership() membership: GroupMemberEntity) {
    return this.groupsService.unarchiveGroup(membership.groupId);
  }
}
```

Lưu ý: **không có** handler nào cho `DELETE /groups/:id` — đúng theo đặc tả (QT-09, không được xóa nhóm vĩnh viễn).

- [ ] **Step 2: Tạo `GroupsModule`**

```ts
// backend/src/modules/groups/groups.module.ts
import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { UsersModule } from '../users/users.module';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsController } from './groups.controller';
import { GroupsService } from './groups.service';
import { BALANCE_CHECKER } from './interfaces/balance-checker.interface';
import { NoopBalanceChecker } from './providers/noop-balance-checker.provider';

@Module({
  imports: [TypeOrmModule.forFeature([GroupEntity, GroupMemberEntity]), AuthModule, UsersModule],
  controllers: [GroupsController],
  providers: [
    GroupsService,
    GroupMembershipGuard,
    // TODO(G1-5): thay bằng BalancesService thật khi module balances xong.
    { provide: BALANCE_CHECKER, useClass: NoopBalanceChecker }
  ],
  exports: [GroupsService]
})
export class GroupsModule {}
```

- [ ] **Step 3: Đăng ký `GroupsModule` vào `AppModule`**

Sửa `backend/src/app.module.ts`:

```ts
import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';

import configuration from './config/configuration';
import { envValidationSchema } from './config/env.validation';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';
import { AuthModule } from './modules/auth/auth.module';
import { GroupsModule } from './modules/groups/groups.module';
import { UploadModule } from './modules/upload/upload.module';
import { UsersModule } from './modules/users/users.module';
import { SharedModule } from './shared/shared.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      load: [configuration],
      validationSchema: envValidationSchema,
      validationOptions: {
        abortEarly: false
      }
    }),
    SharedModule,
    DatabaseModule,
    HealthModule,
    AuthModule,
    UploadModule,
    UsersModule,
    GroupsModule

    // >>> Các module nghiệp vụ được thêm vào đây <<<
  ]
})
export class AppModule {}
```

- [ ] **Step 4: Build và chạy toàn bộ test suite**

Run: `npm run build`
Expected: build thành công.

Run: `npm test`
Expected: PASS toàn bộ (auth, users, groups).

- [ ] **Step 5: Rà lại checklist "Xong khi" của đặc tả gốc**

- [ ] Bảy ca kiểm thử bắt buộc của đặc tả đều có test tương ứng:
  1. Người ngoài nhóm gọi `GET /groups/:id` → 403 — `group-membership.guard.spec.ts`, ca "rejects a caller with no active membership".
  2. `MEMBER` thường gọi `PATCH /groups/:id` → 403 — `group-membership.guard.spec.ts`, ca "rejects a MEMBER on an endpoint that requires OWNER".
  3. Xóa thành viên còn số dư khác 0 → bị từ chối — `groups.service.spec.ts`, `removeMember` ca "rejects removing a member whose balance is not zero".
  4. Lưu trữ nhóm khi còn số dư khác 0 → bị từ chối — `groups.service.spec.ts`, `archiveGroup` ca "rejects archiving when any balance is not zero".
  5. Bỏ lưu trữ nhóm → nhóm về hoạt động — `groups.service.spec.ts`, `unarchiveGroup`.
  6. Không tồn tại endpoint `DELETE /groups/:id` — xác nhận bằng đọc lại `groups.controller.ts`: chỉ có `DELETE /groups/:id/members/:memberId`, không có `DELETE /groups/:id`.
  7. Người đã rời nhóm vẫn còn trong lịch sử — `groups.service.spec.ts`, `getActiveMembers` ca "does not return members who have left the group, but their record still exists".
- [ ] `BalanceChecker` đã khai interface và có ghi chú `TODO(G1-5)` — có ở `noop-balance-checker.provider.ts` và `groups.module.ts`.
- [ ] Tải ảnh lên hoạt động — dùng `POST /upload/image` đã có sẵn (ngoài phạm vi G1-3, không cần làm lại).
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới — mọi handler trong `GroupsController` đều có `@SwaggerDoc(...)`.

- [ ] **Step 6: Commit**

```bash
git add backend/src/modules/groups/groups.controller.ts backend/src/modules/groups/groups.module.ts backend/src/app.module.ts
git commit -m "feat(groups): wire GroupsController and register GroupsModule"
```

---

### Task 7: Kiểm tra cuối cùng

**Files:** không tạo/sửa file mới — chỉ chạy kiểm tra.

- [ ] **Step 1: Chạy lint**

Run: `npm run lint`
Expected: không có lỗi (cảnh báo nếu có phải được xử lý trước khi coi task hoàn tất).

- [ ] **Step 2: Chạy toàn bộ test suite lần cuối**

Run: `npm test`
Expected: PASS toàn bộ, không có test bị skip.

- [ ] **Step 3: Build**

Run: `npm run build`
Expected: build thành công.

- [ ] **Step 4: Xác nhận không còn thay đổi chưa commit**

Run: `git status`
Expected: working tree sạch (mọi thay đổi đã commit ở các task trước).
