import { BadRequestException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { formatMoney, parseMoney, SettlementSuggestion } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
import { DebtorPageDto, RemindDebtorsDto, RemindDebtorsResultDto } from './dto/debt-reminders.dto';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';
import { vietnamDateKey } from './vietnam-time';

type Creditor = Pick<GroupMemberEntity, 'id' | 'groupId' | 'userId'>;
type MemberProfile = { userId: string; displayName: string; avatarUrl: string | null };

/**
 * Nhắc nợ theo số dư nhóm (spec định kỳ & nhắc nợ, Mục B6). `sendDebtReminders` phục vụ lịch DEBT_REMINDER
 * của vòng quét; `listDebtors`/`remindDebtors` phục vụ nút "Nhắc nợ" cá nhân (spec 2026-11-13) — hạn mức
 * riêng, theo cặp chủ nợ – người nợ. Người nợ = `fromMemberId` trong gợi ý thanh toán (số dư âm); người được nợ
 * không bị nhắc. Chống trùng 1 lần/người/nhóm/ngày do khoá chính của `debt_reminder_sends` lo — hai lượt chạy
 * song song thì chỉ một lượt chèn được, nên không ai bị nhắc hai lần.
 */
@Injectable()
export class DebtRemindersService {
  constructor(
    @InjectRepository(DebtReminderSendEntity) private readonly sendRepo: Repository<DebtReminderSendEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly balancesService: BalancesService,
    private readonly groupsService: GroupsService,
    private readonly usersService: UsersService,
    private readonly notificationsService: NotificationsService,
    @InjectRepository(PersonalDebtReminderEntity)
    private readonly personalRepo: Repository<PersonalDebtReminderEntity>
  ) {}

  /** Chạy trong giao dịch của người gọi nếu có; thông báo đi sau commit. */
  async sendDebtReminders(groupId: string, now: Date = new Date()): Promise<void> {
    const { suggestions } = await this.balancesService.getSettlementSuggestions(groupId);
    if (suggestions.length === 0) return;

    const members = await this.groupsService.getActiveMembers(groupId);
    const userOfMember = new Map(members.map((member) => [member.id, member.userId]));
    const debtorUserIds = [
      ...new Set(suggestions.map((s) => userOfMember.get(s.fromMemberId)).filter((id): id is string => !!id))
    ];
    if (debtorUserIds.length === 0) return;

    const sentOn = vietnamDateKey(now);
    const inserted = await this.sendRepo
      .createQueryBuilder()
      .insert()
      .values(debtorUserIds.map((userId) => ({ groupId, userId, sentOn })))
      .orIgnore()
      .returning('user_id')
      .execute();
    const freshUserIds = (inserted.raw as { user_id: string }[]).map((row) => row.user_id);
    if (freshUserIds.length === 0) return;

    this.notificationsService.notifyAfterCommit(async () => {
      const group = await this.groupsService.findGroupOrThrow(groupId);
      const users = await this.usersService.findByIds([...userOfMember.values()]);
      const nameOf = new Map(users.map((user) => [user.id, user.displayName]));
      return freshUserIds.map((userId) => {
        const owed = suggestions.filter((s) => userOfMember.get(s.fromMemberId) === userId);
        const total = owed.reduce((sum, s) => sum + parseMoney(s.amount), 0n);
        const payTo = owed
          .map((s) => `trả ${nameOf.get(userOfMember.get(s.toMemberId)) ?? 'thành viên'} ${formatVnd(s.amount)}`)
          .join(', ');
        return {
          type: 'DEBT_REMINDER' as const,
          recipientIds: [userId],
          title: 'Nhắc nợ',
          body: `Bạn đang nợ ${formatVnd(formatMoney(total))} trong nhóm ${group.name}. Gợi ý: ${payTo}.`,
          data: { type: 'DEBT_REMINDER', groupId }
        };
      });
    });
  }

  /** Nút "Nhắc nợ" cá nhân: một trang người đang nợ `creditor`, kèm cờ đã nhắc hôm nay. */
  async listDebtors(creditor: Creditor, page: number, limit: number, now: Date = new Date()): Promise<DebtorPageDto> {
    const owed = await this.debtsOwedTo(creditor);
    const slice = owed.slice((page - 1) * limit, page * limit);
    const memberIds = slice.map((s) => s.fromMemberId);
    const members = memberIds.length ? await this.memberRepo.find({ where: { id: In(memberIds) } }) : [];
    const userIdByMemberId = new Map(members.map((member) => [member.id, member.userId]));
    const [reminded, profiles] = await Promise.all([
      this.remindedToday(creditor.userId, [...userIdByMemberId.values()], now),
      this.profilesOf(creditor.groupId, memberIds)
    ]);
    return {
      items: slice.map((s) => ({
        memberId: s.fromMemberId,
        displayName: profiles.get(s.fromMemberId)?.displayName ?? 'Thành viên',
        avatarUrl: profiles.get(s.fromMemberId)?.avatarUrl ?? null,
        amount: s.amount,
        remindedToday: reminded.has(userIdByMemberId.get(s.fromMemberId) ?? '')
      })),
      page,
      limit,
      total: owed.length
    };
  }

  /**
   * Gửi nhắc cho những người được chọn (hoặc tất cả). Máy chủ tính lại danh sách người đang nợ ngay lúc này;
   * khoá chính `(chủ nợ, người nợ, ngày)` chặn nhắc lặp kể cả khi hai request chạy song song.
   */
  async remindDebtors(
    creditor: Creditor,
    dto: RemindDebtorsDto,
    now: Date = new Date()
  ): Promise<RemindDebtorsResultDto> {
    if ((dto.all === true) === (dto.debtorMemberIds !== undefined)) {
      throw new BadRequestException('Gửi đúng một trong hai: debtorMemberIds hoặc all');
    }
    await this.groupsService.assertGroupWritable(creditor.groupId);

    const amountOf = new Map((await this.debtsOwedTo(creditor)).map((s) => [s.fromMemberId, s.amount]));
    const requested = dto.all ? [...amountOf.keys()] : (dto.debtorMemberIds ?? []);
    const targets = requested.filter((id) => amountOf.has(id));
    const notOwing = requested.filter((id) => !amountOf.has(id));
    if (targets.length === 0) return { sent: [], alreadyReminded: [], notOwing };

    const members = await this.memberRepo.find({ where: { id: In(targets) } });
    const userIdByMemberId = new Map(members.map((member) => [member.id, member.userId]));
    const missingMemberId = targets.find((memberId) => !userIdByMemberId.has(memberId));
    if (missingMemberId) throw new BadRequestException('Thành viên đang nợ không còn tồn tại');

    const sentOn = vietnamDateKey(now);
    const inserted = await this.personalRepo
      .createQueryBuilder()
      .insert()
      .values(
        targets.map((debtorMemberId) => ({
          creditorMemberId: creditor.id,
          debtorMemberId,
          creditorUserId: creditor.userId,
          debtorUserId: userIdByMemberId.get(debtorMemberId),
          sentOn
        }))
      )
      .orIgnore()
      .returning('debtor_member_id')
      .execute();
    const fresh = new Set((inserted.raw as { debtor_member_id: string }[]).map((row) => row.debtor_member_id));
    const sent = targets.filter((id) => fresh.has(id));
    const alreadyReminded = targets.filter((id) => !fresh.has(id));

    if (sent.length > 0) {
      this.notificationsService.notifyAfterCommit(async () => {
        const group = await this.groupsService.findGroupOrThrow(creditor.groupId);
        const [creditorUser] = await this.usersService.findByIds([creditor.userId]);
        const creditorName = creditorUser?.displayName ?? 'Một thành viên';
        const profiles = await this.profilesOf(creditor.groupId, sent);
        return sent.flatMap((id) => {
          const debtor = profiles.get(id);
          const amount = amountOf.get(id);
          if (!debtor || !amount) return [];
          return [
            {
              type: 'DEBT_REMINDER' as const,
              recipientIds: [debtor.userId],
              title: 'Nhắc nợ',
              body: `${creditorName} nhắc bạn trả ${formatVnd(amount)} trong nhóm ${group.name}.`,
              data: { type: 'DEBT_REMINDER', groupId: creditor.groupId }
            }
          ];
        });
      });
    }
    return { sent, alreadyReminded, notOwing };
  }

  /** Các dòng gợi ý thanh toán trả cho `creditor`: nhiều tiền trước, bằng tiền thì theo memberId (thứ tự cố định). */
  private async debtsOwedTo(creditor: Creditor): Promise<SettlementSuggestion[]> {
    const { suggestions } = await this.balancesService.getSettlementSuggestions(creditor.groupId);
    return suggestions
      .filter((s) => s.toMemberId === creditor.id)
      .sort((a, b) => {
        const diff = parseMoney(b.amount) - parseMoney(a.amount);
        if (diff !== 0n) return diff > 0n ? 1 : -1;
        return a.fromMemberId < b.fromMemberId ? -1 : a.fromMemberId > b.fromMemberId ? 1 : 0;
      });
  }

  private async remindedToday(creditorUserId: string, debtorUserIds: string[], now: Date): Promise<Set<string>> {
    if (debtorUserIds.length === 0) return new Set();
    const rows = await this.personalRepo.find({
      where: { creditorUserId, debtorUserId: In(debtorUserIds), sentOn: vietnamDateKey(now) }
    });
    return new Set(rows.map((row) => row.debtorUserId).filter((userId): userId is string => userId !== null));
  }

  /** memberId → tài khoản, tên, ảnh của các thành viên còn trong nhóm thuộc `memberIds`. */
  private async profilesOf(groupId: string, memberIds: string[]): Promise<Map<string, MemberProfile>> {
    if (memberIds.length === 0) return new Map();
    const members = (await this.groupsService.getActiveMembers(groupId)).filter((m) => memberIds.includes(m.id));
    const users = members.length > 0 ? await this.usersService.findByIds(members.map((m) => m.userId)) : [];
    const userById = new Map(users.map((u) => [u.id, u]));
    return new Map(
      members.map((m) => {
        const user = userById.get(m.userId);
        const profile: MemberProfile = {
          userId: m.userId,
          displayName: user?.displayName ?? 'Thành viên',
          avatarUrl: user?.avatarUrl ?? null
        };
        return [m.id, profile];
      })
    );
  }
}
