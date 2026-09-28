import { HttpStatus, Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import {
  computeBalances,
  formatMoney,
  MoneyString,
  parseMoney,
  suggestSettlements as suggestSettlementsMoney
} from 'src/common/money';
import { BalanceChecker } from 'src/modules/groups/interfaces/balance-checker.interface';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { UsersService } from 'src/modules/users/users.service';
import { SettlementBalanceViewEntity } from './entities/settlement-view.entity';
import { GroupBalancesResponseDto, MemberBalanceDto, SettlementSuggestionsResponseDto } from './dto/balances.dto';

const BALANCE_ERRORS = {
  NON_ZERO_BALANCES: 'NON_ZERO_BALANCES',
  MEMBER_NON_ZERO_BALANCE: 'MEMBER_NON_ZERO_BALANCE'
} as const;

@Injectable()
export class BalancesService implements BalanceChecker {
  private readonly logger = new Logger(BalancesService.name);

  private readonly cache: Map<string, { ts: number; value: Record<string, MoneyString> }> = new Map();
  private readonly CACHE_TTL_MS = 30_000;

  constructor(
    @InjectRepository(ExpenseEntity) private readonly expenseRepo: Repository<ExpenseEntity>,
    @InjectRepository(ExpenseShareEntity) private readonly shareRepo: Repository<ExpenseShareEntity>,
    @InjectRepository(SettlementBalanceViewEntity)
    private readonly settlementRepo: Repository<SettlementBalanceViewEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly groupsService: GroupsService,
    private readonly usersService: UsersService
  ) {}

  async getBalances(groupId: string): Promise<Record<string, MoneyString>> {
    const fromCache = this.cache.get(groupId);
    const now = Date.now();
    if (fromCache && now - fromCache.ts < this.CACHE_TTL_MS) {
      this.logger.verbose(`[Balances] Cache hit group=${groupId}`);
      return fromCache.value;
    }
    this.logger.verbose(`[Balances] Cache compute group=${groupId}`);
    const value = await this.computeBalancesRaw(groupId);
    this.cache.set(groupId, { ts: now, value });
    return value;
  }

  invalidateCache(groupId: string): void {
    this.cache.delete(groupId);
    this.logger.verbose(`[Balances] Cache invalidated group=${groupId}`);
  }

  async assertAllZero(groupId: string): Promise<void> {
    const balances = await this.getBalances(groupId);
    const nonZeroEntries: string[] = [];
    for (const [memberId, bal] of Object.entries(balances)) {
      if (parseMoney(bal, { allowNegative: true }) !== 0n) {
        nonZeroEntries.push(`${memberId}=${bal}`);
      }
    }
    if (nonZeroEntries.length > 0) {
      throw new BusinessException(
        BALANCE_ERRORS.NON_ZERO_BALANCES,
        `Còn ${nonZeroEntries.length} thành viên chưa cân đối tiền bạc: ${nonZeroEntries.join(', ')}`,
        HttpStatus.BAD_REQUEST
      );
    }
  }

  async assertMemberZero(groupId: string, memberId: string): Promise<void> {
    const balances = await this.getBalances(groupId);
    const balStr = balances[memberId] ?? '0';
    const bal = parseMoney(balStr, { allowNegative: true });
    if (bal !== 0n) {
      throw new BusinessException(
        BALANCE_ERRORS.MEMBER_NON_ZERO_BALANCE,
        `Thành viên này còn số dư ${balStr}. Cần cân đối công nợ trước khi rời nhóm.`,
        HttpStatus.BAD_REQUEST
      );
    }
  }

  async getBalancesDetailed(groupId: string): Promise<GroupBalancesResponseDto> {
    const balances = await this.getBalances(groupId);

    const memberIds = Object.keys(balances);
    const members = await this.memberRepo.find({ where: { id: In(memberIds) } });
    const membersById = new Map(members.map((m) => [m.id, m]));

    const userIds = members.map((m) => m.userId);
    const users = userIds.length > 0 ? await this.usersService.findByIds(userIds) : [];
    const usersById = new Map(users.map((u) => [u.id, u]));

    const items: MemberBalanceDto[] = [];
    for (const [memberId, balStr] of Object.entries(balances)) {
      const member = membersById.get(memberId);
      const user = member ? usersById.get(member.userId) : undefined;
      items.push({
        memberId,
        user:
          member && user ? { userId: user.id, displayName: user.displayName, avatarUrl: user.avatarUrl ?? null } : null,
        balance: balStr,
        historicalOnly: !!(member && member.leftAt !== null && member.leftAt !== undefined)
      });
    }

    let total = 0n;
    for (const b of Object.values(balances)) total += parseMoney(b, { allowNegative: true });

    return { balances: items, sumCheck: formatMoney(total) };
  }

  async getSettlementSuggestions(groupId: string): Promise<SettlementSuggestionsResponseDto> {
    const balances = await this.getBalances(groupId);
    const suggestions = suggestSettlementsMoney(balances);
    return { suggestions };
  }

  private async computeBalancesRaw(groupId: string): Promise<Record<string, MoneyString>> {
    const statusFilter: ('ACTIVE' | 'LOCKED')[] = ['ACTIVE', 'LOCKED'];
    const nonDeletedExpenses = await this.expenseRepo.find({
      where: { groupId, status: In(statusFilter) },
      relations: ['shares']
    });

    const completedSettlements = await this.settlementRepo.find({
      where: { groupId, status: 'COMPLETED' }
    });

    const paid: Record<string, MoneyString> = {};
    const owed: Record<string, MoneyString> = {};
    const sent: Record<string, MoneyString> = {};
    const received: Record<string, MoneyString> = {};

    const touchPaid = (mid: string, amt: bigint) => {
      const cur = parseMoney(paid[mid] ?? '0');
      paid[mid] = formatMoney(cur + amt);
    };
    const touchOwed = (mid: string, amt: bigint) => {
      const cur = parseMoney(owed[mid] ?? '0');
      owed[mid] = formatMoney(cur + amt);
    };
    const touchSent = (mid: string, amt: bigint) => {
      const cur = parseMoney(sent[mid] ?? '0');
      sent[mid] = formatMoney(cur + amt);
    };
    const touchReceived = (mid: string, amt: bigint) => {
      const cur = parseMoney(received[mid] ?? '0');
      received[mid] = formatMoney(cur + amt);
    };

    for (const e of nonDeletedExpenses) {
      touchPaid(e.paidByMemberId, parseMoney(e.amount));
      for (const sh of e.shares ?? []) {
        touchOwed(sh.groupMemberId, parseMoney(sh.amount));
      }
    }

    for (const s of completedSettlements) {
      const amt = parseMoney(s.amount);
      touchSent(s.payerMemberId, amt);
      touchReceived(s.payeeMemberId, amt);
    }

    const allMembers = await this.memberRepo.find({ where: { groupId } });
    for (const m of allMembers) {
      if (!(m.id in paid)) paid[m.id] = '0';
      if (!(m.id in owed)) owed[m.id] = '0';
      if (!(m.id in sent)) sent[m.id] = '0';
      if (!(m.id in received)) received[m.id] = '0';
    }

    const result = computeBalances({ paid, owed, sent, received });
    return result;
  }
}
