import { BadRequestException, ForbiddenException, HttpException, HttpStatus, Injectable } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, In, Repository } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendDebtGroupRow, FriendDebtTotal, SharedGroupRef } from 'src/modules/balances/friend-debts';
import { vietnamDateKey } from 'src/modules/recurring/vietnam-time';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { decodeTimestampTextCursor, encodeTimestampTextCursor } from 'src/common/pagination/timestamp-text-cursor';
import {
  FriendDebtDetailDto,
  FriendDebtSummaryPageDto,
  FriendPaymentDto,
  FriendPaymentPageDto
} from './dto/friend-debt-summary.dto';
import { FriendshipsService } from './friendships.service';

interface MemberPairRow {
  creditorMemberId: string;
  debtorMemberId: string;
}

/**
 * Tổng nợ với từng người bạn qua MỌI nhóm chung (nhóm thường và nhóm ẩn của "Sổ nợ") — spec gốc Mục 7.15, nghiệp
 * vụ đã chốt 2026-11-19: tính từ gợi ý thanh toán (`BalancesService.computeFriendDebts`), không cộng song phương
 * từng khoản chi. Vì vậy nhóm đã trả xong theo gợi ý thì về 0, và số ở đây luôn khớp tab "Sổ nợ".
 */
@Injectable()
export class FriendDebtService {
  constructor(
    @InjectDataSource() private readonly dataSource: DataSource,
    @InjectRepository(PersonalDebtReminderEntity)
    private readonly reminderRepo: Repository<PersonalDebtReminderEntity>,
    private readonly notifications: NotificationsService,
    private readonly balances: BalancesService,
    private readonly friendships: FriendshipsService
  ) {}

  /** Bạn có số nợ khác 0, sắp theo friendId (khoá duy nhất) để cursor không lặp, không sót. */
  async list(
    userId: string,
    limit: number,
    cursor?: string,
    now: Date = new Date()
  ): Promise<FriendDebtSummaryPageDto> {
    const debts = (await this.friendDebts(userId))
      .filter((d) => d.netAmount !== '0' && (cursor === undefined || d.friendId > cursor))
      .sort((a, b) => (a.friendId < b.friendId ? -1 : 1));
    const page = debts.slice(0, limit);
    if (page.length === 0) return { items: [], nextCursor: null };

    const friendIds = page.map((d) => d.friendId);
    const [profiles, reminded, awaiting] = await Promise.all([
      this.dataSource.query<{ id: string; displayName: string; avatarUrl: string | null }[]>(
        `SELECT id, username AS "displayName", avatar_url AS "avatarUrl" FROM users WHERE id = ANY($1::uuid[])`,
        [friendIds]
      ),
      this.reminderRepo.find({
        where: { creditorUserId: userId, debtorUserId: In(friendIds), sentOn: vietnamDateKey(now) }
      }),
      this.dataSource.query<{ friendId: string; n: number }[]>(
        `SELECT payer.user_id AS "friendId", count(*)::int AS n
           FROM settlements s
           JOIN group_members me ON me.id = s.payee_member_id AND me.user_id = $1
           JOIN group_members payer ON payer.id = s.payer_member_id
          WHERE s.status = 'AWAITING_CONFIRMATION' AND payer.user_id = ANY($2::uuid[])
          GROUP BY payer.user_id`,
        [userId, friendIds]
      )
    ]);
    const awaitingOf = new Map(awaiting.map((a) => [a.friendId, a.n]));
    const profileOf = new Map(profiles.map((p) => [p.id, p]));
    const remindedToday = new Set(reminded.map((r) => r.debtorUserId));

    return {
      items: page.map((d) => ({
        friendId: d.friendId,
        displayName: profileOf.get(d.friendId)?.displayName ?? 'Thành viên',
        avatarUrl: profileOf.get(d.friendId)?.avatarUrl ?? null,
        netAmount: d.netAmount,
        sharedGroups: d.groups.map((g) => ({ id: g.id, name: g.name, kind: g.kind })),
        remindedToday: remindedToday.has(d.friendId),
        awaitingMyConfirmation: awaitingOf.get(d.friendId) ?? 0
      })),
      nextCursor: debts.length > limit ? page[page.length - 1].friendId : null
    };
  }

  async remind(userId: string, friendId: string): Promise<void> {
    if (!(await this.friendships.areFriends(userId, friendId))) {
      throw new ForbiddenException('Chỉ có thể nhắc nợ bạn bè hiện tại');
    }
    const debt = (await this.friendDebts(userId)).find((d) => d.friendId === friendId);
    const netAmount = BigInt(debt?.netAmount ?? '0');
    if (netAmount <= 0n) throw new BadRequestException('Bạn này hiện không nợ bạn');

    const memberPairs = await this.dataSource.query<MemberPairRow[]>(
      `SELECT mine.id AS "creditorMemberId", theirs.id AS "debtorMemberId"
         FROM group_members mine
         JOIN group_members theirs ON theirs.group_id = mine.group_id
        WHERE mine.user_id = $1 AND theirs.user_id = $2
        ORDER BY mine.group_id, mine.joined_at, mine.id, theirs.joined_at, theirs.id
        LIMIT 1`,
      [userId, friendId]
    );
    const memberPair = memberPairs[0];
    if (!memberPair) throw new BadRequestException('Không tìm thấy nhóm chung để nhắc nợ');

    const sentOn = vietnamDateKey(new Date());
    const inserted = await this.reminderRepo
      .createQueryBuilder()
      .insert()
      .values({
        creditorMemberId: memberPair.creditorMemberId,
        debtorMemberId: memberPair.debtorMemberId,
        creditorUserId: userId,
        debtorUserId: friendId,
        sentOn
      })
      .orIgnore()
      .returning('creditor_user_id')
      .execute();
    const rows = inserted.raw as { creditor_user_id: string }[];
    if (rows.length === 0) {
      throw new HttpException('Bạn đã nhắc người này hôm nay', HttpStatus.TOO_MANY_REQUESTS);
    }

    this.notifications.notifyAfterCommit(async () => {
      const users = await this.dataSource.query<{ id: string; username: string }[]>(
        `SELECT id, username FROM users WHERE id = ANY($1::uuid[])`,
        [[userId, friendId]]
      );
      const creditor = users.find((user) => user.id === userId);
      return [
        {
          type: 'DEBT_REMINDER',
          recipientIds: [friendId],
          title: 'Nhắc nợ',
          body: `${creditor?.username ?? 'Bạn bè'} nhắc bạn trả ${formatVnd(netAmount.toString())} công nợ ở các nhóm chung.`,
          data: { type: 'DEBT_REMINDER', friendId: userId }
        }
      ];
    });
  }

  /**
   * Màn "Nợ với X" (spec 2026-11-19-ban-be-so-no-design.md, Mục 4.1): tổng ròng và từng nguồn (nhóm) có nợ khác 0,
   * kèm thanh toán đang mở giữa hai người trong nguồn đó để mobile chọn đúng nút.
   */
  async detail(userId: string, friendId: string, now: Date = new Date()): Promise<FriendDebtDetailDto> {
    if (!(await this.friendships.areFriends(userId, friendId))) {
      throw new ForbiddenException('Chỉ xem được nợ với bạn bè hiện tại');
    }
    const debt = (await this.friendDebts(userId)).find((d) => d.friendId === friendId);
    const groups = (debt?.groups ?? []).filter((g) => g.amount !== '0');
    const groupIds = groups.map((g) => g.id);

    const [members, open, profiles, reminded] = await Promise.all([
      this.dataSource.query<{ id: string; groupId: string; userId: string; name: string }[]>(
        `SELECT gm.id, gm.group_id AS "groupId", gm.user_id AS "userId", u.username AS name
           FROM group_members gm JOIN users u ON u.id = gm.user_id
          WHERE gm.group_id = ANY($1::uuid[]) AND gm.left_at IS NULL
          ORDER BY gm.joined_at, gm.id`,
        [groupIds]
      ),
      this.dataSource.query<
        {
          id: string;
          groupId: string;
          status: 'PENDING' | 'AWAITING_CONFIRMATION';
          amount: string;
          payer: string;
          payee: string;
        }[]
      >(
        `SELECT id, group_id AS "groupId", status, amount::text AS amount,
                payer_member_id AS payer, payee_member_id AS payee
           FROM settlements
          WHERE group_id = ANY($1::uuid[]) AND status IN ('PENDING', 'AWAITING_CONFIRMATION')
          ORDER BY created_at DESC`,
        [groupIds]
      ),
      this.dataSource.query<{ displayName: string; avatarUrl: string | null }[]>(
        `SELECT username AS "displayName", avatar_url AS "avatarUrl" FROM users WHERE id = $1`,
        [friendId]
      ),
      this.reminderRepo.count({
        where: { creditorUserId: userId, debtorUserId: friendId, sentOn: vietnamDateKey(now) }
      })
    ]);

    const rank = (g: SharedGroupRef) => (g.kind === 'HIDDEN' ? (g.memberCount === 2 ? 0 : 1) : 2);
    const abs = (v: bigint) => (v < 0n ? -v : v);
    const sources = groups
      .map((g) => {
        const inGroup = members.filter((m) => m.groupId === g.id);
        const me = inGroup.find((m) => m.userId === userId);
        const friend = inGroup.find((m) => m.userId === friendId);
        if (!me || !friend) return null;
        const pair = (s: { payer: string; payee: string }) =>
          (s.payer === me.id && s.payee === friend.id) || (s.payer === friend.id && s.payee === me.id);
        const settlement = open.find((s) => s.groupId === g.id && pair(s));
        return {
          group: g,
          dto: {
            groupId: g.id,
            kind: g.kind,
            name: g.name,
            otherMemberNames: inGroup.filter((m) => m !== me && m !== friend).map((m) => m.name),
            myMemberId: me.id,
            friendMemberId: friend.id,
            amount: g.amount,
            openSettlement: settlement
              ? {
                  id: settlement.id,
                  status: settlement.status,
                  amount: settlement.amount,
                  payerIsMe: settlement.payer === me.id
                }
              : null
          }
        };
      })
      .filter((s): s is NonNullable<typeof s> => s !== null)
      .sort((a, b) => {
        const byKind = rank(a.group) - rank(b.group);
        if (byKind !== 0) return byKind;
        const diff = abs(BigInt(b.group.amount)) - abs(BigInt(a.group.amount));
        return diff > 0n ? 1 : diff < 0n ? -1 : 0;
      })
      .map((s) => s.dto);

    return {
      friendId,
      displayName: profiles[0]?.displayName ?? 'Thành viên',
      avatarUrl: profiles[0]?.avatarUrl ?? null,
      netAmount: debt?.netAmount ?? '0',
      remindedToday: reminded > 0,
      sources
    };
  }

  /**
   * Lịch sử thanh toán (màn Bạn bè, nút "Lịch sử"): thanh toán COMPLETED mà mình là người trả hoặc nhận, ở mọi nhóm
   * (kể cả nhóm đã rời, nhóm ẩn của Chi riêng). Mới nhất trước, keyset theo (lúc hoàn tất, id).
   */
  async listPayments(userId: string, limit: number, cursor?: string): Promise<FriendPaymentPageDto> {
    const after = decodeTimestampTextCursor(cursor);
    const rows = await this.dataSource.query<(FriendPaymentDto & { occurredAt: Date; cursorTs: string })[]>(
      `WITH items AS (
         SELECT s.id, s.group_id, g.kind, g.name, COALESCE(s.confirmed_at, s.created_at) AS occurred_at,
                COALESCE(s.actual_amount, s.amount)::text AS amount, s.payer_member_id = me.id AS paid_by_me,
                other.user_id AS counterpart_id
           FROM settlements s
           JOIN group_members me ON me.group_id = s.group_id AND me.user_id = $1
                                AND me.id IN (s.payer_member_id, s.payee_member_id)
           JOIN group_members other ON other.id = CASE WHEN s.payer_member_id = me.id
                                                       THEN s.payee_member_id ELSE s.payer_member_id END
           JOIN groups g ON g.id = s.group_id
          WHERE s.status = 'COMPLETED'
       )
       SELECT i.id, i.group_id AS "groupId", i.kind, i.name AS "groupName", i.occurred_at AS "occurredAt",
              i.occurred_at::text AS "cursorTs", i.amount, i.paid_by_me AS "paidByMe",
              i.counterpart_id AS "counterpartUserId", u.username AS "counterpartName"
         FROM items i JOIN users u ON u.id = i.counterpart_id
        WHERE $2::timestamptz IS NULL OR (i.occurred_at, i.id) < ($2::timestamptz, $3::uuid)
        ORDER BY i.occurred_at DESC, i.id DESC
        LIMIT $4`,
      [userId, after[0], after[1], limit + 1]
    );
    const page = rows.slice(0, limit);
    const last = rows.length > limit ? page[page.length - 1] : null;
    return {
      items: page.map((r) => ({
        id: r.id,
        groupId: r.groupId,
        kind: r.kind,
        groupName: r.groupName,
        occurredAt: new Date(r.occurredAt).toISOString(),
        amount: r.amount,
        paidByMe: r.paidByMe,
        counterpartUserId: r.counterpartUserId,
        counterpartName: r.counterpartName
      })),
      nextCursor: last ? encodeTimestampTextCursor(last.cursorTs, last.id) : null
    };
  }

  /** Nợ với từng người BẠN qua mọi nhóm mình đang ở (kể cả nhóm lưu trữ — gợi ý ở đó luôn rỗng vì QT-09). */
  private async friendDebts(userId: string): Promise<FriendDebtTotal[]> {
    const [groups, friendIds] = await Promise.all([
      this.dataSource.query<FriendDebtGroupRow[]>(
        `SELECT gm.group_id AS "groupId", g.name AS "groupName", gm.id AS "myMemberId", g.kind AS "groupKind"
           FROM group_members gm
           JOIN groups g ON g.id = gm.group_id
          WHERE gm.user_id = $1 AND gm.left_at IS NULL`,
        [userId]
      ),
      this.friendships.listFriendIds(userId)
    ]);
    const friends = new Set(friendIds);
    return (await this.balances.computeFriendDebts(userId, groups)).filter((d) => friends.has(d.friendId));
  }
}
