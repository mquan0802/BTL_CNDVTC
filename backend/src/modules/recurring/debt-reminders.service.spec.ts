import { Repository } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupsService } from 'src/modules/groups/groups.service';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
import { DebtRemindersService } from './debt-reminders.service';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';

const GROUP_ID = 'group-1';

function makeHarness(
  suggestions: { fromMemberId: string; toMemberId: string; amount: string }[],
  freshUserIds: string[]
) {
  const insertQuery = {
    insert: jest.fn().mockReturnThis(),
    values: jest.fn().mockReturnThis(),
    orIgnore: jest.fn().mockReturnThis(),
    returning: jest.fn().mockReturnThis(),
    execute: jest.fn().mockResolvedValue({ raw: freshUserIds.map((user_id) => ({ user_id })) })
  };
  const sendRepo = { createQueryBuilder: jest.fn(() => insertQuery) };
  const balancesService = { getSettlementSuggestions: jest.fn().mockResolvedValue({ suggestions }) };
  const groupsService = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    findGroupOrThrow: jest.fn().mockResolvedValue({ id: GROUP_ID, name: 'Phòng 302' }),
    getActiveMembers: jest.fn().mockResolvedValue([
      { id: 'm-an', userId: 'u-an' },
      { id: 'm-binh', userId: 'u-binh' },
      { id: 'm-chi', userId: 'u-chi' }
    ])
  };
  const usersService = {
    findByIds: jest.fn().mockResolvedValue([
      { id: 'u-an', displayName: 'An' },
      { id: 'u-binh', displayName: 'Bình' },
      { id: 'u-chi', displayName: 'Chi' }
    ])
  };
  const notificationsService = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
  const service = new DebtRemindersService(
    sendRepo as unknown as Repository<DebtReminderSendEntity>,
    balancesService as unknown as BalancesService,
    groupsService as unknown as GroupsService,
    usersService as unknown as UsersService,
    notificationsService as unknown as NotificationsService
  );
  return { service, insertQuery, groupsService, notificationsService };
}

describe('DebtRemindersService', () => {
  it('nhắc người đang nợ, ghi tổng nợ và gợi ý trả cho từng người', async () => {
    const { service, insertQuery, notificationsService } = makeHarness(
      [
        { fromMemberId: 'm-chi', toMemberId: 'm-an', amount: '200000' },
        { fromMemberId: 'm-chi', toMemberId: 'm-binh', amount: '150000' }
      ],
      ['u-chi']
    );

    await service.sendDebtReminders(GROUP_ID, new Date('2026-11-10T13:00:00.000Z'));

    expect(insertQuery.values).toHaveBeenCalledWith([{ groupId: GROUP_ID, userId: 'u-chi', sentOn: '2026-11-10' }]);
    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    await expect(build()).resolves.toEqual([
      {
        type: 'DEBT_REMINDER',
        recipientIds: ['u-chi'],
        title: 'Nhắc nợ',
        body: 'Bạn đang nợ 350.000đ trong nhóm Phòng 302. Gợi ý: trả An 200.000đ, trả Bình 150.000đ.',
        data: { type: 'DEBT_REMINDER', groupId: GROUP_ID }
      }
    ]);
  });

  it('chỉ gửi cho người được ghi mới hôm nay (RETURNING) — người đã bị nhắc thì lặng lẽ bỏ qua', async () => {
    const { service, notificationsService } = makeHarness(
      [
        { fromMemberId: 'm-binh', toMemberId: 'm-an', amount: '100000' },
        { fromMemberId: 'm-chi', toMemberId: 'm-an', amount: '100000' }
      ],
      ['u-binh']
    );

    await service.sendDebtReminders(GROUP_ID);

    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    const inputs = await build();
    expect(inputs.map((input) => input.recipientIds)).toEqual([['u-binh']]);
  });

  it('không ai nợ thì không ghi gì, không gửi gì', async () => {
    const { service, insertQuery, notificationsService } = makeHarness([], []);

    await service.sendDebtReminders(GROUP_ID);

    expect(insertQuery.execute).not.toHaveBeenCalled();
    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('mọi người đều đã bị nhắc hôm nay thì không gửi gì', async () => {
    const { service, notificationsService } = makeHarness(
      [{ fromMemberId: 'm-chi', toMemberId: 'm-an', amount: '100000' }],
      []
    );

    await service.sendDebtReminders(GROUP_ID);

    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('remindNow kiểm nhóm còn ghi được trước khi nhắc', async () => {
    const { service, groupsService } = makeHarness([], []);
    groupsService.assertGroupWritable.mockRejectedValue(new Error('Nhóm đã lưu trữ, không thể chỉnh sửa'));

    await expect(service.remindNow(GROUP_ID)).rejects.toThrow('Nhóm đã lưu trữ');
  });
});
