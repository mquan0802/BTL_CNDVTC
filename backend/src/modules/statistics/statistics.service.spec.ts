import { Repository } from 'typeorm';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { StatisticsGranularity } from './dto/statistics.dto';
import { StatisticsService } from './statistics.service';

const GROUP_A = 'group-a';
const GROUP_B = 'group-b';
const MEMBER_A = 'member-a';
const MEMBER_A_OLD = 'member-a-old';
const MEMBER_B = 'member-b';
const MEMBER_C_LEFT = 'member-c-left';
const FOOD = 'category-food';

function expense(
  id: string,
  amount: string,
  options: {
    categoryId?: string | null;
    status?: ExpenseEntity['status'];
    groupId?: string;
    spentAt?: string;
    payer?: string;
  } = {}
): ExpenseEntity {
  return {
    id,
    groupId: options.groupId ?? GROUP_A,
    title: 'Expense',
    description: null,
    categoryId: options.categoryId ?? null,
    paidByMemberId: options.payer ?? MEMBER_A,
    createdBy: 'user-a',
    amount,
    splitType: 'EQUAL',
    receiptUrl: null,
    status: options.status ?? 'ACTIVE',
    version: 1,
    spentAt: new Date(options.spentAt ?? '2026-01-15T12:00:00.000Z'),
    createdAt: new Date('2026-01-15T12:00:00.000Z'),
    updatedAt: new Date('2026-01-15T12:00:00.000Z'),
    shares: []
  };
}

function member(id: string, userId: string, groupId: string, leftAt: Date | null = null): GroupMemberEntity {
  return {
    id,
    userId,
    groupId,
    role: 'MEMBER',
    joinedAt: new Date('2026-01-01T00:00:00.000Z'),
    leftAt
  };
}

function makeService(
  options: {
    expenses?: ExpenseEntity[];
    shares?: ExpenseShareEntity[];
    members?: GroupMemberEntity[];
    categories?: ExpenseCategoryEntity[];
    groups?: GroupEntity[];
    users?: UserEntity[];
  } = {}
) {
  const expenseRepo = { find: jest.fn().mockResolvedValue(options.expenses ?? []) };
  const shareRepo = {
    find: jest.fn().mockResolvedValue(options.shares ?? []),
    findBy: jest.fn().mockResolvedValue(options.shares ?? [])
  };
  const categoryRepo = { findBy: jest.fn().mockResolvedValue(options.categories ?? []) };
  const members = options.members ?? [];
  const memberRepo = {
    find: jest.fn().mockResolvedValue(members),
    count: jest.fn().mockResolvedValue(members.filter((m) => m.groupId === GROUP_A && m.leftAt === null).length)
  };
  const groupRepo = { findBy: jest.fn().mockResolvedValue(options.groups ?? []) };
  const userRepo = { findBy: jest.fn().mockResolvedValue(options.users ?? []) };

  const service = new StatisticsService(
    expenseRepo as unknown as Repository<ExpenseEntity>,
    shareRepo as unknown as Repository<ExpenseShareEntity>,
    categoryRepo as unknown as Repository<ExpenseCategoryEntity>,
    memberRepo as unknown as Repository<GroupMemberEntity>,
    groupRepo as unknown as Repository<GroupEntity>,
    userRepo as unknown as Repository<UserEntity>
  );
  return { service, expenseRepo, shareRepo };
}

describe('StatisticsService', () => {
  it('excludes soft-deleted expenses and reconciles category totals with exact BigInt totals', async () => {
    const bigAmount = '9007199254740993';
    const { service } = makeService({
      expenses: [
        expense('expense-big', bigAmount, { categoryId: FOOD }),
        expense('expense-other', '7', { spentAt: '2026-02-01T01:00:00.000Z', payer: MEMBER_B }),
        expense('expense-deleted', '500', { categoryId: FOOD, status: 'DELETED' })
      ],
      shares: [
        { expenseId: 'expense-big', groupMemberId: MEMBER_A, amount: bigAmount } as ExpenseShareEntity,
        { expenseId: 'expense-other', groupMemberId: MEMBER_B, amount: '7' } as ExpenseShareEntity,
        { expenseId: 'expense-deleted', groupMemberId: MEMBER_A, amount: '500' } as ExpenseShareEntity
      ],
      members: [member(MEMBER_A, 'user-a', GROUP_A), member(MEMBER_B, 'user-b', GROUP_A)],
      categories: [{ id: FOOD, name: 'Ăn uống', groupId: GROUP_A } as ExpenseCategoryEntity],
      users: [
        { id: 'user-a', username: 'A', avatarUrl: null } as UserEntity,
        { id: 'user-b', username: 'B', avatarUrl: null } as UserEntity
      ]
    });

    const summary = await service.getGroupSummary(GROUP_A, {});
    const categories = await service.getByCategory(GROUP_A, {});
    const members = await service.getByMember(GROUP_A, {});

    expect(summary.totalSpent).toBe('9007199254741000');
    expect(summary.expenseCount).toBe(2);
    expect(summary.memberCount).toBe(2);
    expect(categories.reduce((total, category) => total + BigInt(category.totalAmount), 0n).toString()).toBe(
      summary.totalSpent
    );
    expect(categories).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ category: 'Ăn uống', totalAmount: bigAmount, expenseCount: 1 }),
        expect.objectContaining({ category: null, totalAmount: '7', expenseCount: 1 })
      ])
    );
    expect(members.find((item) => item.memberId === MEMBER_A)).toMatchObject({
      totalPaid: bigAmount,
      totalOwed: bigAmount
    });
    expect(members.find((item) => item.memberId === MEMBER_B)).toMatchObject({
      totalPaid: '7',
      totalOwed: '7'
    });
  });

  it('returns empty arrays for a date interval with no matching expenses', async () => {
    const { service } = makeService({
      expenses: [expense('expense-1', '100')],
      members: [member(MEMBER_A, 'user-a', GROUP_A)]
    });
    const emptyRange = { from: '2026-02-01T00:00:00.000Z', to: '2026-01-01T00:00:00.000Z' };

    expect(await service.getByCategory(GROUP_A, emptyRange)).toEqual([]);
    expect(await service.getTimeline(GROUP_A, { ...emptyRange, granularity: StatisticsGranularity.DAY })).toEqual([]);
    expect(await service.getByMember(GROUP_A, emptyRange)).toEqual([]);
  });

  it('buckets monthly statistics by Vietnam time rather than UTC', async () => {
    const { service } = makeService({
      expenses: [
        expense('before-month-boundary', '10', { spentAt: '2026-01-31T16:59:59.000Z' }),
        expense('at-month-boundary', '20', { spentAt: '2026-01-31T17:00:00.000Z' })
      ]
    });

    const timeline = await service.getTimeline(GROUP_A, { granularity: StatisticsGranularity.MONTH });

    expect(timeline).toEqual([
      { period: '2026-01', totalAmount: '10', expenseCount: 1 },
      { period: '2026-02', totalAmount: '20', expenseCount: 1 }
    ]);
  });

  it('counts personal shares only for groups where the user is currently a member', async () => {
    const { service } = makeService({
      members: [
        member(MEMBER_A, 'user-a', GROUP_A),
        member(MEMBER_A_OLD, 'user-a', GROUP_A, new Date('2026-02-01T00:00:00.000Z')),
        member(MEMBER_B, 'user-a', GROUP_B),
        member(MEMBER_C_LEFT, 'user-a', 'group-left', new Date('2026-02-01T00:00:00.000Z'))
      ],
      expenses: [
        expense('a-current', '100', { groupId: GROUP_A }),
        expense('a-previous-membership', '200', { groupId: GROUP_A }),
        expense('b-current', '300', { groupId: GROUP_B }),
        expense('group-left-expense', '400', { groupId: 'group-left' })
      ],
      shares: [
        { expenseId: 'a-current', groupMemberId: MEMBER_A, amount: '40' } as ExpenseShareEntity,
        { expenseId: 'a-previous-membership', groupMemberId: MEMBER_A_OLD, amount: '60' } as ExpenseShareEntity,
        { expenseId: 'b-current', groupMemberId: MEMBER_B, amount: '90' } as ExpenseShareEntity,
        { expenseId: 'group-left-expense', groupMemberId: MEMBER_C_LEFT, amount: '120' } as ExpenseShareEntity
      ],
      groups: [
        { id: GROUP_A, name: 'A' } as GroupEntity,
        { id: GROUP_B, name: 'B' } as GroupEntity,
        { id: 'group-left', name: 'Left' } as GroupEntity
      ]
    });

    const result = await service.getPersonalStatistics('user-a', {});

    expect(result).toEqual({
      totalSpentAcrossGroups: '190',
      byGroup: [
        { groupId: GROUP_A, name: 'A', totalOwed: '100' },
        { groupId: GROUP_B, name: 'B', totalOwed: '90' }
      ]
    });
  });
});
