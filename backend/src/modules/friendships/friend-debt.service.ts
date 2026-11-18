import { BadRequestException, ForbiddenException, HttpException, HttpStatus, Injectable } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, In, Repository } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendDebtGroupRow, FriendDebtTotal } from 'src/modules/balances/friend-debts';
import { vietnamDateKey } from 'src/modules/recurring/vietnam-time';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { FriendDebtSummaryPageDto } from './dto/friend-debt-summary.dto';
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
    const [profiles, reminded] = await Promise.all([
      this.dataSource.query<{ id: string; displayName: string; avatarUrl: string | null }[]>(
        `SELECT id, username AS "displayName", avatar_url AS "avatarUrl" FROM users WHERE id = ANY($1::uuid[])`,
        [friendIds]
      ),
      this.reminderRepo.find({
        where: { creditorUserId: userId, debtorUserId: In(friendIds), sentOn: vietnamDateKey(now) }
      })
    ]);
    const profileOf = new Map(profiles.map((p) => [p.id, p]));
    const remindedToday = new Set(reminded.map((r) => r.debtorUserId));

    return {
      items: page.map((d) => ({
        friendId: d.friendId,
        displayName: profileOf.get(d.friendId)?.displayName ?? 'Thành viên',
        avatarUrl: profileOf.get(d.friendId)?.avatarUrl ?? null,
        netAmount: d.netAmount,
        sharedGroups: d.groups.map((g) => ({ id: g.id, name: g.name })),
        remindedToday: remindedToday.has(d.friendId)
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

  /** Nợ với từng người BẠN qua mọi nhóm mình đang ở (kể cả nhóm lưu trữ — gợi ý ở đó luôn rỗng vì QT-09). */
  private async friendDebts(userId: string): Promise<FriendDebtTotal[]> {
    const [groups, friendIds] = await Promise.all([
      this.dataSource.query<FriendDebtGroupRow[]>(
        `SELECT gm.group_id AS "groupId", g.name AS "groupName", gm.id AS "myMemberId"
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
