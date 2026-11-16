import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { FriendDebtService } from 'src/modules/friendships/friend-debt.service';
import {
  createIntegrationModule,
  eventually,
  purgeSeeded,
  seedExpense,
  seedGroup
} from 'src/test-support/integration-module';

describe('FriendDebtService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;
  let debt: FriendDebtService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [FriendDebtService] });
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
    debt = moduleRef.get(FriendDebtService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(async () => {
    if (seeded.groupIds.length > 0) {
      await ds.query(`DELETE FROM settlements WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    }
    await purgeSeeded(ds, seeded);
    seeded.groupIds.length = 0;
    seeded.userIds.length = 0;
  });

  async function group(memberCount = 3) {
    const result = await seedGroup(ds, memberCount);
    seeded.groupIds.push(result.groupId);
    seeded.userIds.push(...result.userIds);
    return result;
  }

  async function addFriend(userA: string, userB: string): Promise<void> {
    const [userLowId, userHighId] = userA < userB ? [userA, userB] : [userB, userA];
    await ds.query(`INSERT INTO friendships (user_low_id, user_high_id, friend_date) VALUES ($1, $2, now())`, [
      userLowId,
      userHighId
    ]);
  }

  async function addSettlement(
    groupId: string,
    payerMemberId: string,
    payeeMemberId: string,
    amount: string,
    status: string,
    actualAmount: string | null = null
  ): Promise<void> {
    await ds.query(
      `INSERT INTO settlements
         (group_id, payer_member_id, payee_member_id, amount, actual_amount, payment_method, status, created_by_member_id)
       VALUES ($1, $2, $3, $4, $5, 'MANUAL', $6, $2)`,
      [groupId, payerMemberId, payeeMemberId, amount, actualAmount, status]
    );
  }

  it('cộng đúng hai chiều, chỉ settlement COMPLETED dùng actualAmount; nhóm lưu trữ chỉ còn trong sharedGroups', async () => {
    const active = await group(3);
    const [me, friend, other] = active.userIds;
    const [meMember, friendMember] = active.memberIds;
    await addFriend(me, friend);

    await seedExpense(expenses, {
      groupId: active.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [meMember, friendMember],
      amount: '200'
    });
    await seedExpense(expenses, {
      groupId: active.groupId,
      payerUserId: friend,
      payerMemberId: friendMember,
      participantMemberIds: [meMember, friendMember],
      amount: '100'
    });
    await addSettlement(active.groupId, friendMember, meMember, '30', 'COMPLETED', '25');
    await addSettlement(active.groupId, meMember, friendMember, '5', 'COMPLETED');
    await addSettlement(active.groupId, friendMember, meMember, '500', 'PENDING');
    await addSettlement(active.groupId, meMember, friendMember, '500', 'AWAITING_CONFIRMATION');

    const archived = await ds.query<{ id: string }[]>(
      `INSERT INTO groups (name, created_by, status) VALUES ('Nhóm lưu trữ', $1, 'ARCHIVED') RETURNING id`,
      [me]
    );
    const archivedGroupId = archived[0].id;
    seeded.groupIds.push(archivedGroupId);
    const archivedMembers = await ds.query<{ id: string; userId: string }[]>(
      `INSERT INTO group_members (group_id, user_id, role)
       VALUES ($1, $2, 'OWNER'), ($1, $3, 'MEMBER')
       RETURNING id, user_id AS "userId"`,
      [archivedGroupId, me, friend]
    );
    const archivedMe = archivedMembers.find((member) => member.userId === me);
    const archivedFriend = archivedMembers.find((member) => member.userId === friend);
    await seedExpense(expenses, {
      groupId: archivedGroupId,
      payerUserId: me,
      payerMemberId: archivedMe.id,
      participantMemberIds: [archivedMe.id, archivedFriend.id],
      amount: '2000'
    });

    const page = await debt.list(me, 20);
    expect(page.items).toHaveLength(1);
    expect(page.items[0].friendId).toBe(friend);
    expect(page.items[0].netAmount).toBe('30');
    expect(page.items[0].sharedGroups).toEqual(
      expect.arrayContaining([
        { id: active.groupId, name: 'Nhóm test' },
        { id: archivedGroupId, name: 'Nhóm lưu trữ' }
      ])
    );
    expect(page.nextCursor).toBeNull();
    expect(page.items.some((item) => item.friendId === other)).toBe(false);
  });

  it('keyset paging omits zero balances without repeating or skipping non-zero friends', async () => {
    const g = await group(4);
    const [me, friendA, friendB, zeroFriend] = g.userIds;
    const [meMember, memberA, memberB] = g.memberIds;
    await Promise.all([addFriend(me, friendA), addFriend(me, friendB), addFriend(me, zeroFriend)]);
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [meMember, memberA],
      amount: '200'
    });
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: friendB,
      payerMemberId: memberB,
      participantMemberIds: [meMember, memberB],
      amount: '100'
    });

    const page1 = await debt.list(me, 1);
    expect(page1.items).toHaveLength(1);
    expect(page1.nextCursor).not.toBeNull();
    const page2 = await debt.list(me, 1, page1.nextCursor);
    const allItems = [...page1.items, ...page2.items];

    expect(allItems.map((item) => item.friendId).sort()).toEqual([friendA, friendB].sort());
    expect(new Set(allItems.map((item) => item.friendId)).size).toBe(2);
    expect(page2.nextCursor).toBeNull();
  });

  it('nhắc được bạn hiện nợ; nhắc lần hai trong ngày trả 429', async () => {
    const g = await group(2);
    const [me, friend] = g.userIds;
    const [meMember, friendMember] = g.memberIds;
    await addFriend(me, friend);
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [meMember, friendMember],
      amount: '200'
    });

    await expect(debt.remind(me, friend)).resolves.toBeUndefined();
    await expect(debt.remind(me, friend)).rejects.toMatchObject({ status: 429 });
    await eventually(async () => {
      const rows = await ds.query<{ total: string }[]>(
        `SELECT COUNT(*)::text AS total FROM notifications WHERE user_id = $1 AND type = 'DEBT_REMINDER'`,
        [friend]
      );
      expect(rows[0].total).toBe('1');
    });
  });

  it('không nhắc người không còn là bạn hoặc người không nợ mình', async () => {
    const g = await group(3);
    const [me, friend, stranger] = g.userIds;
    const [meMember, friendMember] = g.memberIds;
    await addFriend(me, friend);
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: friend,
      payerMemberId: friendMember,
      participantMemberIds: [meMember, friendMember],
      amount: '200'
    });

    await expect(debt.remind(me, friend)).rejects.toBeInstanceOf(BadRequestException);
    await expect(debt.remind(me, stranger)).rejects.toBeInstanceOf(ForbiddenException);
  });
});
