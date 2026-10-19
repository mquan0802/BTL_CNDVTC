import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Between, FindOperator, In, IsNull, LessThanOrEqual, MoreThanOrEqual, Not, Repository } from 'typeorm';
import { formatMoney, parseMoney } from 'src/common/money';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import {
  CategoryStatisticsDto,
  GroupStatisticsSummaryDto,
  MemberStatisticsDto,
  PersonalStatisticsDto,
  StatisticsGranularity,
  StatisticsQueryDto,
  TimelineStatisticsDto
} from './dto/statistics.dto';

const VIETNAM_TIME_ZONE = 'Asia/Ho_Chi_Minh';

interface CategoryTotal {
  total: bigint;
  count: number;
}

interface MemberTotals {
  paid: bigint;
  owed: bigint;
}

interface TimelineTotal {
  total: bigint;
  count: number;
}

@Injectable()
export class StatisticsService {
  constructor(
    @InjectRepository(ExpenseEntity) private readonly expenseRepo: Repository<ExpenseEntity>,
    @InjectRepository(ExpenseShareEntity) private readonly shareRepo: Repository<ExpenseShareEntity>,
    @InjectRepository(ExpenseCategoryEntity) private readonly categoryRepo: Repository<ExpenseCategoryEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(UserEntity) private readonly userRepo: Repository<UserEntity>
  ) {}

  async getGroupSummary(groupId: string, query: StatisticsQueryDto): Promise<GroupStatisticsSummaryDto> {
    const expenses = await this.getGroupExpenses(groupId, query);
    const total = this.sum(expenses.map((expense) => expense.amount));
    const members = (await this.memberRepo.find({ where: { groupId, leftAt: IsNull() }, select: ['id'] })).filter(
      (member) => member.groupId === groupId && member.leftAt === null
    );

    return {
      totalSpent: formatMoney(total),
      expenseCount: expenses.length,
      averagePerExpense: formatMoney(expenses.length ? total / BigInt(expenses.length) : 0n),
      memberCount: members.length
    };
  }

  async getByCategory(groupId: string, query: StatisticsQueryDto): Promise<CategoryStatisticsDto[]> {
    const expenses = await this.getGroupExpenses(groupId, query);
    if (!expenses.length) return [];

    const totals = new Map<string | null, CategoryTotal>();
    for (const expense of expenses) {
      const current = totals.get(expense.categoryId) ?? { total: 0n, count: 0 };
      current.total += parseMoney(expense.amount);
      current.count += 1;
      totals.set(expense.categoryId, current);
    }

    const categoryIds = [...totals.keys()].filter((id): id is string => id !== null);
    const categories = categoryIds.length ? await this.categoryRepo.findBy({ id: In(categoryIds) }) : [];
    const names = new Map(categories.map((category) => [category.id, category.name]));
    const totalSpent = this.sum(expenses.map((expense) => expense.amount));

    return [...totals.entries()]
      .map(([categoryId, value]) => ({
        category: categoryId === null ? null : (names.get(categoryId) ?? null),
        totalAmount: formatMoney(value.total),
        expenseCount: value.count,
        percentage: totalSpent === 0n ? 0 : (Number(value.total) / Number(totalSpent)) * 100
      }))
      .sort((a, b) => (a.category ?? '').localeCompare(b.category ?? ''));
  }

  async getTimeline(
    groupId: string,
    query: StatisticsQueryDto & { granularity: StatisticsGranularity }
  ): Promise<TimelineStatisticsDto[]> {
    const expenses = await this.getGroupExpenses(groupId, query);
    const totals = new Map<string, TimelineTotal>();

    for (const expense of expenses) {
      const period = this.periodFor(expense.spentAt, query.granularity);
      const current = totals.get(period) ?? { total: 0n, count: 0 };
      current.total += parseMoney(expense.amount);
      current.count += 1;
      totals.set(period, current);
    }

    return [...totals.entries()]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([period, value]) => ({
        period,
        totalAmount: formatMoney(value.total),
        expenseCount: value.count
      }));
  }

  async getByMember(groupId: string, query: StatisticsQueryDto): Promise<MemberStatisticsDto[]> {
    const [allMembers, expenses] = await Promise.all([
      this.memberRepo.find({ where: { groupId }, order: { joinedAt: 'ASC' } }),
      this.getGroupExpenses(groupId, query)
    ]);
    const members = allMembers.filter((member) => member.groupId === groupId);
    if (!expenses.length) return [];
    if (!members.length) return [];

    const users = await this.userRepo.findBy({ id: In([...new Set(members.map((member) => member.userId))]) });
    const userById = new Map(users.map((user) => [user.id, user]));
    const totals = new Map(members.map((member) => [member.id, { paid: 0n, owed: 0n } satisfies MemberTotals]));
    const expenseIds = expenses.map((expense) => expense.id);
    const shares = expenseIds.length ? await this.shareRepo.findBy({ expenseId: In(expenseIds) }) : [];
    const expenseIdSet = new Set(expenseIds);

    for (const expense of expenses) {
      const paid = totals.get(expense.paidByMemberId);
      if (paid) paid.paid += parseMoney(expense.amount);
    }
    for (const share of shares) {
      if (!expenseIdSet.has(share.expenseId)) continue;
      const owed = totals.get(share.groupMemberId);
      if (owed) owed.owed += parseMoney(share.amount);
    }

    return members.map((member) => {
      const user = userById.get(member.userId);
      if (!user) {
        throw new Error(`Không tìm thấy người dùng ${member.userId} của thành viên nhóm ${member.id}`);
      }
      const total = totals.get(member.id);
      if (!total) throw new Error(`Thiếu tổng hợp thống kê cho thành viên nhóm ${member.id}`);
      return {
        memberId: member.id,
        user: { id: user.id, displayName: user.username, avatarUrl: user.avatarUrl },
        totalPaid: formatMoney(total.paid),
        totalOwed: formatMoney(total.owed)
      };
    });
  }

  async getPersonalStatistics(userId: string, query: StatisticsQueryDto): Promise<PersonalStatisticsDto> {
    const memberships = (await this.memberRepo.find({ where: { userId } })).filter(
      (member) => member.userId === userId
    );
    const activeGroupIds = new Set(
      memberships.filter((member) => member.leftAt === null).map((member) => member.groupId)
    );
    if (!activeGroupIds.size) return { totalSpentAcrossGroups: '0', byGroup: [] };

    const relevantMemberships = memberships.filter((member) => activeGroupIds.has(member.groupId));
    const shares = await this.shareRepo.find({
      where: { groupMemberId: In(relevantMemberships.map((member) => member.id)) }
    });
    const relevantMemberIds = new Set(relevantMemberships.map((member) => member.id));
    const personalShares = shares.filter((share) => relevantMemberIds.has(share.groupMemberId));
    const expenseIds = [...new Set(personalShares.map((share) => share.expenseId))];
    const dateFilter = this.spentAtFilter(query);
    const expenses = expenseIds.length
      ? await this.expenseRepo.find({
          where: {
            id: In(expenseIds),
            groupId: In([...activeGroupIds]),
            status: Not('DELETED'),
            ...(dateFilter ? { spentAt: dateFilter } : {})
          }
        })
      : [];
    const expenseIdSet = new Set(expenseIds);
    const eligibleExpenses = expenses.filter(
      (expense) =>
        activeGroupIds.has(expense.groupId) && expenseIdSet.has(expense.id) && this.matchesPeriod(expense, query)
    );
    if (!eligibleExpenses.length) return { totalSpentAcrossGroups: '0', byGroup: [] };
    const eligibleIds = new Set(eligibleExpenses.map((expense) => expense.id));
    const membershipsByGroupMemberId = new Map(relevantMemberships.map((member) => [member.id, member.groupId]));
    const totals = new Map([...activeGroupIds].map((groupId) => [groupId, 0n]));
    const groupByExpenseId = new Map(eligibleExpenses.map((expense) => [expense.id, expense.groupId]));

    for (const share of personalShares) {
      if (!eligibleIds.has(share.expenseId)) continue;
      const groupId = membershipsByGroupMemberId.get(share.groupMemberId);
      if (groupId && groupByExpenseId.get(share.expenseId) === groupId) {
        totals.set(groupId, totals.get(groupId) + parseMoney(share.amount));
      }
    }

    const groups = await this.groupRepo.findBy({ id: In([...activeGroupIds]) });
    const groupName = new Map(groups.map((group) => [group.id, group.name]));
    const byGroup = [...activeGroupIds]
      .filter((groupId) => groupName.has(groupId))
      .map((groupId) => ({
        groupId,
        name: groupName.get(groupId),
        totalOwed: formatMoney(totals.get(groupId) ?? 0n)
      }))
      .sort((a, b) => a.name.localeCompare(b.name));

    return {
      totalSpentAcrossGroups: formatMoney(byGroup.reduce((total, group) => total + parseMoney(group.totalOwed), 0n)),
      byGroup
    };
  }

  private async getGroupExpenses(groupId: string, query: StatisticsQueryDto): Promise<ExpenseEntity[]> {
    const dateFilter = this.spentAtFilter(query);
    const expenses = await this.expenseRepo.find({
      where: { groupId, status: Not('DELETED'), ...(dateFilter ? { spentAt: dateFilter } : {}) }
    });
    return expenses.filter((expense) => expense.groupId === groupId && this.matchesPeriod(expense, query));
  }

  private spentAtFilter(query: StatisticsQueryDto): FindOperator<Date> | undefined {
    if (query.from && query.to) return Between(new Date(query.from), new Date(query.to));
    if (query.from) return MoreThanOrEqual(new Date(query.from));
    if (query.to) return LessThanOrEqual(new Date(query.to));
    return undefined;
  }

  private matchesPeriod(expense: ExpenseEntity, query: StatisticsQueryDto): boolean {
    if (expense.status === 'DELETED') return false;
    const timestamp = expense.spentAt.getTime();
    if (query.from && timestamp < new Date(query.from).getTime()) return false;
    if (query.to && timestamp > new Date(query.to).getTime()) return false;
    return true;
  }

  private sum(amounts: string[]): bigint {
    return amounts.reduce((total, amount) => total + parseMoney(amount), 0n);
  }

  private periodFor(date: Date, granularity: StatisticsGranularity): string {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: VIETNAM_TIME_ZONE,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit'
    }).formatToParts(date);
    const values = new Map(parts.map((part) => [part.type, part.value]));
    const year = values.get('year');
    const month = values.get('month');
    const day = values.get('day');

    if (granularity === StatisticsGranularity.MONTH) return `${year}-${month}`;
    if (granularity === StatisticsGranularity.DAY) return `${year}-${month}-${day}`;

    const localDate = new Date(Date.UTC(Number(year), Number(month) - 1, Number(day)));
    const daysSinceMonday = (localDate.getUTCDay() + 6) % 7;
    localDate.setUTCDate(localDate.getUTCDate() - daysSinceMonday);
    return `${localDate.getUTCFullYear()}-${String(localDate.getUTCMonth() + 1).padStart(2, '0')}-${String(
      localDate.getUTCDate()
    ).padStart(2, '0')}`;
  }
}
