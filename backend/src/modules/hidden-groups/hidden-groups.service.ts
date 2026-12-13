import { BadRequestException, ForbiddenException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { decodeTimestampTextCursor, encodeTimestampTextCursor } from 'src/common/pagination/timestamp-text-cursor';
import { escapeLikePattern } from 'src/modules/expenses/search/expense-search.util';
import { Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendDebtGroupRow } from 'src/modules/balances/friend-debts';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupSettingsEntity } from 'src/modules/groups/entities/group-settings.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { UsersService } from 'src/modules/users/users.service';
import { DebtBookExpensePageDto, FriendDebtResponseDto } from './dto/hidden-groups.dto';
import { hiddenGroupName, hiddenMemberKey } from './hidden-groups.logic';

interface ExpenseRow {
  id: string;
  groupId: string;
  spentAt: Date;
  cursorTs: string;
  title: string;
  amount: string;
  status: string;
  payerMemberId: string;
  myMemberId: string;
  myShare: string;
}

/** Nhóm ẩn của tab "Sổ nợ" (spec 2026-11-18-nhom-an-no-ca-nhan-design.md). */
@Injectable()
export class HiddenGroupsService {
  constructor(
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(GroupSettingsEntity) private readonly settingsRepo: Repository<GroupSettingsEntity>,
    private readonly friendships: FriendshipsService,
    private readonly balances: BalancesService,
    private readonly users: UsersService
  ) {}

  /**
   * Tìm hoặc tạo nhóm ẩn cho {người gọi} ∪ memberUserIds. Idempotent: cùng tập người (thứ tự nào cũng được)
   * trả cùng một nhóm; hai request song song đụng `UQ_groups_hidden_member_key` thì bên thua đọc lại nhóm
   * của bên thắng. Mọi thành viên là MEMBER — không ai là chủ nhóm, nên route quản trị tự từ chối.
   */
  @Transactional()
  async openHiddenGroup(userId: string, memberUserIds: string[]): Promise<{ groupId: string }> {
    if (memberUserIds.includes(userId)) {
      throw new BadRequestException('Không cần chọn chính mình');
    }
    for (const other of memberUserIds) {
      if (!(await this.friendships.areFriends(userId, other))) {
        throw new ForbiddenException('Chỉ ghi nợ được với bạn bè');
      }
    }

    const memberKey = hiddenMemberKey([userId, ...memberUserIds]);
    const existing = await this.groupRepo.findOne({ where: { kind: 'HIDDEN', memberKey } });
    if (existing) return { groupId: existing.id };

    const allUserIds = memberKey.split(',');
    const names = new Map((await this.users.findByIds(allUserIds)).map((u) => [u.id, u.displayName]));
    const inserted = await this.groupRepo
      .createQueryBuilder()
      .insert()
      .values({
        name: hiddenGroupName(allUserIds.map((id) => names.get(id) ?? 'Thành viên')),
        createdBy: userId,
        kind: 'HIDDEN',
        memberKey
      })
      .orIgnore()
      .returning('id')
      .execute();
    const groupId = (inserted.raw as { id: string }[])[0]?.id;
    if (!groupId) {
      const winner = await this.groupRepo.findOneOrFail({ where: { kind: 'HIDDEN', memberKey } });
      return { groupId: winner.id };
    }

    await this.memberRepo.insert(allUserIds.map((id) => ({ groupId, userId: id, role: GroupMemberRole.MEMBER })));
    await this.settingsRepo.insert({ groupId });
    return { groupId };
  }

  /**
   * Danh sách tab Chi riêng (spec 2026-11-19-ban-be-so-no-design.md, Mục 4.2): khoản chi còn hiệu lực trong mọi nhóm
   * ẩn mình đang ở, mới nhất trước, phân trang keyset theo (spent_at, id). Không gồm thanh toán — xem ở Lịch sử
   * thanh toán của tab Bạn bè.
   */
  async listExpenses(
    userId: string,
    limit: number,
    cursor?: string,
    filter: { paidBy?: 'me' | 'others'; from?: string; to?: string; q?: string } = {}
  ): Promise<DebtBookExpensePageDto> {
    const after = decodeTimestampTextCursor(cursor);
    const q = filter.q?.trim();

    const rows = await this.memberRepo.query<ExpenseRow[]>(
      `SELECT e.id, e.group_id AS "groupId", e.spent_at AS "spentAt", e.spent_at::text AS "cursorTs", e.title,
              e.amount::text AS amount, e.status, e.paid_by_member_id AS "payerMemberId", my.id AS "myMemberId",
              COALESCE((SELECT sum(s.amount) FROM expense_shares s
                         WHERE s.expense_id = e.id AND s.group_member_id = my.id), 0)::text AS "myShare"
         FROM group_members my
         JOIN groups g ON g.id = my.group_id AND g.kind = 'HIDDEN'
         JOIN expenses e ON e.group_id = my.group_id AND e.status <> 'DELETED'
        WHERE my.user_id = $1 AND my.left_at IS NULL
          AND ($2::timestamptz IS NULL OR (e.spent_at, e.id) < ($2::timestamptz, $3::uuid))
          AND ($5::text IS NULL OR ($5 = 'me') = (e.paid_by_member_id = my.id))
          AND ($6::timestamptz IS NULL OR e.spent_at >= $6::timestamptz)
          AND ($7::timestamptz IS NULL OR e.spent_at < $7::timestamptz)
          AND ($8::text IS NULL OR unaccent(e.title) ILIKE unaccent($8::text))
        ORDER BY e.spent_at DESC, e.id DESC
        LIMIT $4`,
      [
        userId,
        after[0],
        after[1],
        limit + 1,
        filter.paidBy ?? null,
        filter.from ?? null,
        filter.to ?? null,
        q ? `%${escapeLikePattern(q)}%` : null
      ]
    );
    const page = rows.slice(0, limit);

    const groupIds = [...new Set(page.map((r) => r.groupId))];
    const members = await this.memberRepo.query<{ id: string; groupId: string; name: string }[]>(
      `SELECT gm.id, gm.group_id AS "groupId", u.username AS name
         FROM group_members gm JOIN users u ON u.id = gm.user_id
        WHERE gm.group_id = ANY($1::uuid[])
        ORDER BY gm.joined_at, gm.id`,
      [groupIds]
    );
    const nameOf = new Map(members.map((m) => [m.id, m.name]));

    const last = rows.length > limit ? page[page.length - 1] : null;
    return {
      items: page.map((r) => ({
        id: r.id,
        groupId: r.groupId,
        spentAt: new Date(r.spentAt).toISOString(),
        title: r.title,
        amount: r.amount,
        status: r.status,
        payerName: nameOf.get(r.payerMemberId) ?? 'Thành viên',
        paidByMe: r.payerMemberId === r.myMemberId,
        otherMemberNames: members.filter((m) => m.groupId === r.groupId && m.id !== r.myMemberId).map((m) => m.name),
        myShare: r.myShare
      })),
      nextCursor: last ? encodeTimestampTextCursor(last.cursorTs, last.id) : null
    };
  }

  /** Số nợ ròng với từng người bạn qua các nhóm ẩn mình đang ở — `BalancesService.computeFriendDebts`. */
  async listDebts(userId: string): Promise<FriendDebtResponseDto[]> {
    const groups = await this.memberRepo.query<FriendDebtGroupRow[]>(
      `SELECT gm.group_id AS "groupId", g.name AS "groupName", gm.id AS "myMemberId"
         FROM group_members gm
         JOIN groups g ON g.id = gm.group_id
        WHERE gm.user_id = $1 AND gm.left_at IS NULL AND g.kind = 'HIDDEN'`,
      [userId]
    );
    const totals = await this.balances.computeFriendDebts(userId, groups);
    const profiles = new Map((await this.users.findByIds(totals.map((t) => t.friendId))).map((u) => [u.id, u]));
    return totals.map((t) => ({
      ...t,
      displayName: profiles.get(t.friendId)?.displayName ?? 'Thành viên',
      avatarUrl: profiles.get(t.friendId)?.avatarUrl ?? null
    }));
  }
}
