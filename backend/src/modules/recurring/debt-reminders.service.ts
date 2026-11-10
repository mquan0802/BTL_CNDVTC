import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { formatMoney, parseMoney } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupsService } from 'src/modules/groups/groups.service';
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';
import { vietnamDateKey } from './vietnam-time';

/**
 * Nhắc nợ theo số dư nhóm (spec định kỳ & nhắc nợ, Mục B6). Dùng chung cho lịch DEBT_REMINDER của vòng quét
 * và nút "Nhắc nợ" của chủ nhóm. Người nợ = `fromMemberId` trong gợi ý thanh toán (số dư âm); người được nợ
 * không bị nhắc. Chống trùng 1 lần/người/nhóm/ngày do khoá chính của `debt_reminder_sends` lo — hai lượt chạy
 * song song thì chỉ một lượt chèn được, nên không ai bị nhắc hai lần.
 */
@Injectable()
export class DebtRemindersService {
  constructor(
    @InjectRepository(DebtReminderSendEntity) private readonly sendRepo: Repository<DebtReminderSendEntity>,
    private readonly balancesService: BalancesService,
    private readonly groupsService: GroupsService,
    private readonly usersService: UsersService,
    private readonly notificationsService: NotificationsService
  ) {}

  /** Nút "Nhắc nợ" của chủ nhóm. Ai đã bị nhắc hôm nay thì bỏ qua lặng lẽ — không báo lại cho chủ nhóm. */
  async remindNow(groupId: string): Promise<void> {
    await this.groupsService.assertGroupWritable(groupId);
    await this.sendDebtReminders(groupId);
  }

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
}
