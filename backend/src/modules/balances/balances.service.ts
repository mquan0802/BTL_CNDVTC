import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { formatMoney, MoneyString, parseMoney, suggestSettlements as suggestSettlementsMoney } from 'src/common/money';
import { BalanceChecker } from 'src/modules/groups/interfaces/balance-checker.interface';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import { GroupBalancesResponseDto, MemberBalanceDto, SettlementSuggestionsResponseDto } from './dto/balances.dto';

const BALANCE_ERRORS = {
  NON_ZERO_BALANCES: 'NON_ZERO_BALANCES',
  MEMBER_NON_ZERO_BALANCE: 'MEMBER_NON_ZERO_BALANCE'
} as const;

@Injectable()
export class BalancesService implements BalanceChecker {
  constructor(
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly usersService: UsersService
  ) {}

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

  /**
   * Mục 6.1: số dư = (paid + sent) − (owed + received), tính lại từ dữ liệu gốc mỗi lần gọi.
   * Postgres cộng sẵn theo từng thành viên nên chỉ trả về một dòng mỗi người, dù nhóm có
   * hàng triệu dòng chia — công thức giống hệt `computeBalances` (src/common/money).
   * Thành viên đã rời nhóm vẫn có mặt (số dư lịch sử). Kiểu decimal(20,0) nên SUM không lẻ.
   */
  async getBalances(groupId: string): Promise<Record<string, MoneyString>> {
    const rows = await this.memberRepo.query<{ memberId: string; balance: string }[]>(
      `SELECT gm.id AS "memberId", COALESCE(SUM(x.amt), 0)::text AS balance
         FROM group_members gm
         LEFT JOIN (
           SELECT e.paid_by_member_id AS mid, e.amount AS amt              -- paid
             FROM expenses e WHERE e.group_id = $1 AND e.status IN ('ACTIVE', 'LOCKED')
           UNION ALL
           SELECT sh.group_member_id, -sh.amount                            -- owed
             FROM expense_shares sh JOIN expenses e ON e.id = sh.expense_id
            WHERE e.group_id = $1 AND e.status IN ('ACTIVE', 'LOCKED')
           UNION ALL                                                        -- QĐ-G: số thực nhận thắng
           SELECT s.payer_member_id, COALESCE(s.actual_amount, s.amount)    -- sent
             FROM settlements s WHERE s.group_id = $1 AND s.status = 'COMPLETED'
           UNION ALL
           SELECT s.payee_member_id, -COALESCE(s.actual_amount, s.amount)   -- received
             FROM settlements s WHERE s.group_id = $1 AND s.status = 'COMPLETED'
         ) x ON x.mid = gm.id
        WHERE gm.group_id = $1
        GROUP BY gm.id
        ORDER BY gm.id`,
      [groupId]
    );
    return Object.fromEntries(rows.map((r) => [r.memberId, r.balance]));
  }
}
