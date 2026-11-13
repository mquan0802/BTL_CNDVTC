import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { formatMoney, MoneyString, parseMoney, suggestSettlements as suggestSettlementsMoney } from 'src/common/money';
import { BalanceChecker } from 'src/modules/groups/interfaces/balance-checker.interface';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import {
  GroupBalancesResponseDto,
  MemberBalanceDto,
  PayablePageDto,
  SettlementSuggestionsResponseDto
} from './dto/balances.dto';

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
