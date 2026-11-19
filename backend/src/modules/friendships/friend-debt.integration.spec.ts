import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { FriendDebtService } from 'src/modules/friendships/friend-debt.service';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from 'src/modules/friendships/interfaces/friend-notification-dispatcher.interface';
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
    moduleRef = await createIntegrationModule({
      providers: [FriendDebtService, FriendshipsService, { provide: FRIEND_NOTIFICATION_DISPATCHER, useValue: {} }]
    });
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
    // friendships khoá ngoại RESTRICT tới users: không xoá trước thì purgeSeeded hỏng và để lại rác trên DB dùng chung.
    await ds.query(`DELETE FROM friendships WHERE user_low_id = ANY($1::uuid[]) OR user_high_id = ANY($1::uuid[])`, [
      seeded.userIds
    ]);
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

  it('cộng đúng hai chiều, chỉ settlement COMPLETED dùng actualAmount; nhóm lưu trữ có trong sharedGroups', async () => {
    const active = await group(3);
    const [me, friend, other] = active.userIds;
    const [meMember, friendMember, otherMember] = active.memberIds;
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
    // Chưa COMPLETED thì không tính. Mỗi cặp chỉ được một thanh toán đang mở (UQ_settlements_pending_pair).
    await addSettlement(active.groupId, friendMember, meMember, '500', 'PENDING');
    await addSettlement(active.groupId, meMember, otherMember, '500', 'AWAITING_CONFIRMATION');

    const archived = await ds.query<{ id: string }[]>(
      `INSERT INTO groups (name, created_by, status) VALUES ('Nhóm lưu trữ', $1, 'ARCHIVED') RETURNING id`,
      [me]
    );
    const archivedGroupId = archived[0].id;
    seeded.groupIds.push(archivedGroupId);
    // QT-09: nhóm chỉ lưu trữ được khi mọi số dư bằng 0, nên gợi ý ở đây rỗng — chỉ góp mặt trong sharedGroups.
    await ds.query(`INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'OWNER'), ($1, $3, 'MEMBER')`, [
      archivedGroupId,
      me,
      friend
    ]);

    const page = await debt.list(me, 20);
    expect(page.items).toHaveLength(1);
    expect(page.items[0].friendId).toBe(friend);
    expect(page.items[0].netAmount).toBe('30');
    expect(page.items[0].sharedGroups).toEqual(
      expect.arrayContaining([
        { id: active.groupId, name: 'Nhóm test', kind: 'GROUP' },
        { id: archivedGroupId, name: 'Nhóm lưu trữ', kind: 'GROUP' }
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
    // Tôi trả hộ A 200 và B 100 → gợi ý: A trả tôi 200, B trả tôi 100; zeroFriend không dính gì.
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [memberA],
      amount: '200'
    });
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [memberB],
      amount: '100'
    });

    const page1 = await debt.list(me, 1);
    expect(page1.items).toHaveLength(1);
    expect(page1.nextCursor).not.toBeNull();
    const page2 = await debt.list(me, 1, page1.nextCursor);
    const allItems = [...page1.items, ...page2.items];

    expect(allItems.map((item) => item.friendId).sort()).toEqual([friendA, friendB].sort());
    expect(new Set(allItems.map((item) => item.friendId)).size).toBe(2);
    expect(Object.fromEntries(allItems.map((item) => [item.friendId, item.netAmount]))).toEqual({
      [friendA]: '200',
      [friendB]: '100'
    });
    expect(page2.nextCursor).toBeNull();
  });

  it('không còn nợ ảo: nợ đi theo gợi ý thanh toán, trả theo gợi ý xong thì về 0 ở mọi người', async () => {
    // Tôi (B) trả hộ A 100; C trả hộ tôi 100 → số dư A −100, tôi 0, C +100 → gợi ý: A trả thẳng C 100.
    const g = await group(3);
    const [me, a, c] = g.userIds;
    const [meMember, memberA, memberC] = g.memberIds;
    await Promise.all([addFriend(me, a), addFriend(me, c), addFriend(c, a)]);
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [memberA],
      amount: '100'
    });
    await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: c,
      payerMemberId: memberC,
      participantMemberIds: [meMember],
      amount: '100'
    });

    // Cách cộng song phương cũ sẽ hiện "A nợ tôi 100" và "tôi nợ C 100" — giờ tôi không dính khoản nào.
    expect((await debt.list(me, 20)).items).toEqual([]);
    expect((await debt.list(c, 20)).items.map((i) => [i.friendId, i.netAmount])).toEqual([[a, '100']]);

    await addSettlement(g.groupId, memberA, memberC, '100', 'COMPLETED');
    expect((await debt.list(c, 20)).items).toEqual([]);
    expect((await debt.list(a, 20)).items).toEqual([]);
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
