import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import {
  formatMoney,
  MoneyString,
  parseMoney,
  SettlementSuggestion,
  suggestSettlements as suggestSettlementsMoney
} from 'src/common/money';
import { BalanceChecker } from 'src/modules/groups/interfaces/balance-checker.interface';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import {
  GroupBalancesResponseDto,
  MemberBalanceDto,
  PayablePageDto,
  SettlementSuggestionsResponseDto
} from './dto/balances.dto';
import { aggregateFriendDebts, FriendDebtGroupRow, FriendDebtTotal } from './friend-debts';

const BALANCE_ERRORS = {
  NON_ZERO_BALANCES: 'NON_ZERO_BALANCES',
  MEMBER_NON_ZERO_BALANCE: 'MEMBER_NON_ZERO_BALANCE',
  UNAPPROVED_EXPENSES_EXIST: 'UNAPPROVED_EXPENSES_EXIST'
} as const;

@Injectable()
export class BalancesService implements BalanceChecker {
  constructor(
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly usersService: UsersService
  ) {}

  async assertAllZero(groupId: string): Promise<void> {
    await this.assertNoUnapproved(groupId);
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
    await this.assertNoUnapproved(groupId, memberId);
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

  /**
   * ĐT-09: khoản chi chưa đồng thuận không nằm trong số dư, nên "số dư bằng 0" chưa đủ để rời nhóm. Thành viên
   * dính khoản chưa duyệt (người tạo hoặc người cần đồng thuận) phải xử lý xong trước; `memberId` bỏ trống = cả nhóm.
   */
  private async assertNoUnapproved(groupId: string, memberId?: string): Promise<void> {
    const [{ n }] = await this.memberRepo.query<{ n: string }[]>(
      `SELECT count(*)::text AS n
         FROM expenses e
        WHERE e.group_id = $1 AND e.status IN ('PENDING_APPROVAL', 'REJECTED')
          AND ($2::uuid IS NULL
               OR e.created_by = (SELECT user_id FROM group_members WHERE id = $2::uuid)
               OR EXISTS (SELECT 1 FROM expense_approvals a WHERE a.expense_id = e.id AND a.group_member_id = $2::uuid))`,
      [groupId, memberId ?? null]
    );
    if (n !== '0') {
      throw new BusinessException(
        BALANCE_ERRORS.UNAPPROVED_EXPENSES_EXIST,
        `Còn ${n} khoản chi chưa được đồng thuận. Hãy đồng thuận, sửa hoặc xoá chúng trước.`,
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
    const balancesByGroup = await this.getBalancesForGroups(groups.map((g) => g.groupId));
    const rows = groups
      .flatMap((g) => {
        const balances = balancesByGroup.get(g.groupId) ?? {};
        // Chỉ người có số dư âm mới đứng ở phía trả trong gợi ý — nhóm mình không âm thì khỏi chạy thuật toán.
        if (parseMoney(balances[g.myMemberId] ?? '0', { allowNegative: true }) >= 0n) return [];
        return suggestSettlementsMoney(balances)
          .filter((s) => s.fromMemberId === g.myMemberId)
          .map((s) => ({ groupId: g.groupId, groupName: g.groupName, memberId: s.toMemberId, amount: s.amount }));
      })
      .sort((a, b) => {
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

  /**
   * Số dư của nhiều nhóm cho các màn tổng hợp ("Sổ nợ", "Bạn cần trả"): mỗi nhóm một câu, chạy song song.
   * ponytail: G nhóm = G câu (đo ở balances.perf.integration.spec.ts: G = 1.000 mất ~0,8 giây trên Docker). Khi lên
   * production có nhiều người dùng thật thì cache theo (groupId, groups.revision) — đã thử nghiệm, xem spec nhóm ẩn
   * Mục 7.6. Gộp thành một câu SQL thì KHÔNG được: planner quét toàn bảng expense_shares.
   */
  async getBalancesForGroups(groupIds: string[]): Promise<Map<string, Record<string, MoneyString>>> {
    const balances = await Promise.all(groupIds.map((id) => this.getBalances(id)));
    return new Map(groupIds.map((id, i) => [id, balances[i]]));
  }

  /**
   * Nợ theo từng người cùng nhóm, qua các nhóm `groups` của `userId` — nghiệp vụ ở `aggregateFriendDebts`. Nơi DUY
   * NHẤT tính số này, để tab "Sổ nợ" và tổng nợ ở màn bạn bè luôn ra cùng một số. Nhóm mà số dư của mình bằng 0
   * không có dòng gợi ý nào dính tới mình, nên khỏi chạy thuật toán.
   */
  async computeFriendDebts(userId: string, groups: FriendDebtGroupRow[]): Promise<FriendDebtTotal[]> {
    if (groups.length === 0) return [];
    const groupIds = groups.map((g) => g.groupId);
    const [members, balancesByGroup] = await Promise.all([
      this.memberRepo.find({ where: { groupId: In(groupIds), leftAt: IsNull() } }),
      this.getBalancesForGroups(groupIds)
    ]);
    const suggestionsByGroup = new Map<string, SettlementSuggestion[]>();
    for (const g of groups) {
      const balances = balancesByGroup.get(g.groupId) ?? {};
      if (parseMoney(balances[g.myMemberId] ?? '0', { allowNegative: true }) !== 0n) {
        suggestionsByGroup.set(g.groupId, suggestSettlementsMoney(balances));
      }
    }
    return aggregateFriendDebts(userId, groups, members, suggestionsByGroup);
  }
}
