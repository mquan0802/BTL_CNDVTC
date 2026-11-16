import { BadRequestException, ForbiddenException, HttpException, HttpStatus, Injectable } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { vietnamDateKey } from 'src/modules/recurring/vietnam-time';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { FriendDebtSummaryItemDto, FriendDebtSummaryPageDto, SharedDebtGroupDto } from './dto/friend-debt-summary.dto';

const SCAN_SIZE = 100;
const START_CURSOR = '00000000-0000-0000-0000-000000000000';

interface FriendRow {
  friendId: string;
  displayName: string;
  avatarUrl: string | null;
}

interface AmountRow {
  friendId: string;
  amount: string;
}

interface SharedGroupRow {
  friendId: string;
  groupId: string;
  groupName: string;
}

interface MemberPairRow {
  creditorMemberId: string;
  debtorMemberId: string;
}

@Injectable()
export class FriendDebtService {
  constructor(
    @InjectDataSource() private readonly dataSource: DataSource,
    @InjectRepository(PersonalDebtReminderEntity)
    private readonly reminderRepo: Repository<PersonalDebtReminderEntity>,
    private readonly notifications: NotificationsService
  ) {}

  async list(userId: string, limit: number, cursor?: string): Promise<FriendDebtSummaryPageDto> {
    const items: FriendDebtSummaryItemDto[] = [];
    let scanAfter = cursor ?? START_CURSOR;
    let pageCursor: string | null = null;

    for (;;) {
      const candidates = await this.dataSource.query<FriendRow[]>(
        `SELECT CASE WHEN f.user_low_id = $1 THEN f.user_high_id ELSE f.user_low_id END AS "friendId",
                u.username AS "displayName",
                u.avatar_url AS "avatarUrl"
           FROM friendships f
           JOIN users u
             ON u.id = CASE WHEN f.user_low_id = $1 THEN f.user_high_id ELSE f.user_low_id END
          WHERE (f.user_low_id = $1 OR f.user_high_id = $1)
            AND CASE WHEN f.user_low_id = $1 THEN f.user_high_id ELSE f.user_low_id END > $2::uuid
          ORDER BY "friendId"
          LIMIT $3`,
        [userId, scanAfter, SCAN_SIZE + 1]
      );
      if (candidates.length === 0) return { items, nextCursor: null };

      const batch = candidates.slice(0, SCAN_SIZE);
      const friendIds = batch.map((friend) => friend.friendId);
      const [expenseTotals, settlementTotals, sharedGroups] = await Promise.all([
        this.expenseTotals(userId, friendIds),
        this.settlementTotals(userId, friendIds),
        this.sharedGroups(userId, friendIds)
      ]);
      const expensesByFriend = new Map(expenseTotals.map((row) => [row.friendId, BigInt(row.amount)]));
      const settlementsByFriend = new Map(settlementTotals.map((row) => [row.friendId, BigInt(row.amount)]));
      const groupsByFriend = this.groupsByFriend(sharedGroups);

      for (const friend of batch) {
        scanAfter = friend.friendId;
        const netAmount =
          (expensesByFriend.get(friend.friendId) ?? 0n) + (settlementsByFriend.get(friend.friendId) ?? 0n);
        if (netAmount !== 0n) {
          if (items.length === limit) return { items, nextCursor: pageCursor };
          items.push({
            friendId: friend.friendId,
            displayName: friend.displayName,
            avatarUrl: friend.avatarUrl,
            netAmount: netAmount.toString(),
            sharedGroups: groupsByFriend.get(friend.friendId) ?? []
          });
          if (items.length === limit) pageCursor = friend.friendId;
        }
      }

      if (candidates.length <= batch.length) return { items, nextCursor: null };
    }
  }

  async remind(userId: string, friendId: string): Promise<void> {
    const friendship = await this.dataSource.query<{ exists: boolean }[]>(
      `SELECT EXISTS (
         SELECT 1 FROM friendships
          WHERE (user_low_id = $1 AND user_high_id = $2)
             OR (user_low_id = $2 AND user_high_id = $1)
       ) AS "exists"`,
      [userId, friendId]
    );
    if (!friendship[0]?.exists) throw new ForbiddenException('Chỉ có thể nhắc nợ bạn bè hiện tại');

    const [expenseTotals, settlementTotals] = await Promise.all([
      this.expenseTotals(userId, [friendId]),
      this.settlementTotals(userId, [friendId])
    ]);
    const netAmount = BigInt(expenseTotals[0]?.amount ?? '0') + BigInt(settlementTotals[0]?.amount ?? '0');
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

  private async expenseTotals(userId: string, friendIds: string[]): Promise<AmountRow[]> {
    if (friendIds.length === 0) return [];
    const rows: AmountRow[] = await this.dataSource.query<AmountRow[]>(
      `WITH friend_groups AS (
         SELECT DISTINCT other.user_id AS friend_id, mine.group_id
           FROM group_members mine
           JOIN group_members other ON other.group_id = mine.group_id
           JOIN friendships f
             ON (f.user_low_id = $1 AND f.user_high_id = other.user_id)
             OR (f.user_high_id = $1 AND f.user_low_id = other.user_id)
          WHERE mine.user_id = $1
            AND other.user_id = ANY($2::uuid[])
       ),
       contributions AS (
         SELECT fg.friend_id, sh.amount AS delta
           FROM friend_groups fg
           JOIN groups g ON g.id = fg.group_id AND g.status = 'ACTIVE'
           JOIN expenses e ON e.group_id = fg.group_id AND e.status IN ('ACTIVE', 'LOCKED')
           JOIN expense_shares sh ON sh.expense_id = e.id
          WHERE EXISTS (
                  SELECT 1 FROM group_members payer
                   WHERE payer.group_id = fg.group_id
                     AND payer.user_id = $1
                     AND payer.id = e.paid_by_member_id
                )
            AND EXISTS (
                  SELECT 1 FROM group_members share
                   WHERE share.group_id = fg.group_id
                     AND share.user_id = fg.friend_id
                     AND share.id = sh.group_member_id
                )
         UNION ALL
         SELECT fg.friend_id, -sh.amount AS delta
           FROM friend_groups fg
           JOIN groups g ON g.id = fg.group_id AND g.status = 'ACTIVE'
           JOIN expenses e ON e.group_id = fg.group_id AND e.status IN ('ACTIVE', 'LOCKED')
           JOIN expense_shares sh ON sh.expense_id = e.id
          WHERE EXISTS (
                  SELECT 1 FROM group_members payer
                   WHERE payer.group_id = fg.group_id
                     AND payer.user_id = fg.friend_id
                     AND payer.id = e.paid_by_member_id
                )
            AND EXISTS (
                  SELECT 1 FROM group_members share
                   WHERE share.group_id = fg.group_id
                     AND share.user_id = $1
                     AND share.id = sh.group_member_id
                )
       )
       SELECT friend_id AS "friendId", COALESCE(SUM(delta), 0)::text AS amount
         FROM contributions
        GROUP BY friend_id`,
      [userId, friendIds]
    );
    return rows;
  }

  private async settlementTotals(userId: string, friendIds: string[]): Promise<AmountRow[]> {
    if (friendIds.length === 0) return [];
    const rows: AmountRow[] = await this.dataSource.query<AmountRow[]>(
      `WITH friend_groups AS (
         SELECT DISTINCT other.user_id AS friend_id, mine.group_id
           FROM group_members mine
           JOIN group_members other ON other.group_id = mine.group_id
           JOIN friendships f
             ON (f.user_low_id = $1 AND f.user_high_id = other.user_id)
             OR (f.user_high_id = $1 AND f.user_low_id = other.user_id)
          WHERE mine.user_id = $1
            AND other.user_id = ANY($2::uuid[])
       ),
       contributions AS (
         SELECT fg.friend_id,
                CASE
                  WHEN EXISTS (
                    SELECT 1 FROM group_members payer
                     WHERE payer.group_id = fg.group_id
                       AND payer.user_id = $1
                       AND payer.id = s.payer_member_id
                  )
                  THEN COALESCE(s.actual_amount, s.amount)
                  ELSE -COALESCE(s.actual_amount, s.amount)
                END AS delta
           FROM friend_groups fg
           JOIN groups g ON g.id = fg.group_id AND g.status = 'ACTIVE'
           JOIN settlements s ON s.group_id = fg.group_id AND s.status = 'COMPLETED'
          WHERE (
                  EXISTS (
                    SELECT 1 FROM group_members payer
                     WHERE payer.group_id = fg.group_id
                       AND payer.user_id = $1
                       AND payer.id = s.payer_member_id
                  )
                  AND EXISTS (
                    SELECT 1 FROM group_members payee
                     WHERE payee.group_id = fg.group_id
                       AND payee.user_id = fg.friend_id
                       AND payee.id = s.payee_member_id
                  )
                )
             OR (
                  EXISTS (
                    SELECT 1 FROM group_members payer
                     WHERE payer.group_id = fg.group_id
                       AND payer.user_id = fg.friend_id
                       AND payer.id = s.payer_member_id
                  )
                  AND EXISTS (
                    SELECT 1 FROM group_members payee
                     WHERE payee.group_id = fg.group_id
                       AND payee.user_id = $1
                       AND payee.id = s.payee_member_id
                  )
                )
       )
       SELECT friend_id AS "friendId", COALESCE(SUM(delta), 0)::text AS amount
         FROM contributions
        GROUP BY friend_id`,
      [userId, friendIds]
    );
    return rows;
  }

  private async sharedGroups(userId: string, friendIds: string[]): Promise<SharedGroupRow[]> {
    if (friendIds.length === 0) return [];
    const rows: SharedGroupRow[] = await this.dataSource.query<SharedGroupRow[]>(
      `SELECT DISTINCT other.user_id AS "friendId", g.id AS "groupId", g.name AS "groupName"
         FROM group_members mine
         JOIN group_members other ON other.group_id = mine.group_id
         JOIN groups g ON g.id = mine.group_id
         JOIN friendships f
           ON (f.user_low_id = $1 AND f.user_high_id = other.user_id)
           OR (f.user_high_id = $1 AND f.user_low_id = other.user_id)
        WHERE mine.user_id = $1
          AND other.user_id = ANY($2::uuid[])
        ORDER BY other.user_id, g.id`,
      [userId, friendIds]
    );
    return rows;
  }

  private groupsByFriend(rows: SharedGroupRow[]): Map<string, SharedDebtGroupDto[]> {
    const result = new Map<string, SharedDebtGroupDto[]>();
    for (const row of rows) {
      const groups = result.get(row.friendId) ?? [];
      groups.push({ id: row.groupId, name: row.groupName });
      result.set(row.friendId, groups);
    }
    return result;
  }
}
