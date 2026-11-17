import { BadRequestException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
import { DebtRemindersService } from './debt-reminders.service';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';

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
  const memberRepo = { find: jest.fn().mockResolvedValue([]) };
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
    memberRepo as unknown as Repository<GroupMemberEntity>,
    balancesService as unknown as BalancesService,
    groupsService as unknown as GroupsService,
    usersService as unknown as UsersService,
    notificationsService as unknown as NotificationsService,
    {} as Repository<PersonalDebtReminderEntity>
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
});

const NOW = new Date('2026-11-13T05:00:00.000Z'); // 12:00 giờ VN → sentOn '2026-11-13'
const AN = { id: 'm-an', groupId: GROUP_ID, userId: 'u-an' };

/** An là chủ nợ. `remindedToday` = các debtor An đã nhắc hôm nay; `fresh` = các debtor INSERT chèn được. */
function makePersonalHarness(
  suggestions: { fromMemberId: string; toMemberId: string; amount: string }[],
  opts: { remindedToday?: string[]; fresh?: string[] } = {}
) {
  const insertQuery = {
    insert: jest.fn().mockReturnThis(),
    values: jest.fn().mockReturnThis(),
    orIgnore: jest.fn().mockReturnThis(),
    returning: jest.fn().mockReturnThis(),
    execute: jest.fn().mockResolvedValue({ raw: (opts.fresh ?? []).map((debtor_member_id) => ({ debtor_member_id })) })
  };
  const personalRepo = {
    find: jest.fn().mockResolvedValue((opts.remindedToday ?? []).map((debtorUserId) => ({ debtorUserId }))),
    createQueryBuilder: jest.fn(() => insertQuery)
  };
  const memberRepo = {
    find: jest.fn().mockResolvedValue([
      { id: 'm-an', userId: 'u-an' },
      { id: 'm-binh', userId: 'u-binh' },
      { id: 'm-chi', userId: 'u-chi' },
      { id: 'm-dung', userId: 'u-dung' }
    ])
  };
  const balancesService = { getSettlementSuggestions: jest.fn().mockResolvedValue({ suggestions }) };
  const groupsService = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    findGroupOrThrow: jest.fn().mockResolvedValue({ id: GROUP_ID, name: 'Phòng 302' }),
    getActiveMembers: jest.fn().mockResolvedValue([
      { id: 'm-an', userId: 'u-an' },
      { id: 'm-binh', userId: 'u-binh' },
      { id: 'm-chi', userId: 'u-chi' },
      { id: 'm-dung', userId: 'u-dung' }
    ])
  };
  const usersService = {
    findByIds: jest.fn((ids: string[]) =>
      Promise.resolve(
        [
          { id: 'u-an', displayName: 'An', avatarUrl: null },
          { id: 'u-binh', displayName: 'Bình', avatarUrl: 'https://a/b.png' },
          { id: 'u-chi', displayName: 'Chi', avatarUrl: null },
          { id: 'u-dung', displayName: 'Dũng', avatarUrl: null }
        ].filter((u) => ids.includes(u.id))
      )
    )
  };
  const notificationsService = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
  const service = new DebtRemindersService(
    {} as Repository<DebtReminderSendEntity>,
    memberRepo as unknown as Repository<GroupMemberEntity>,
    balancesService as unknown as BalancesService,
    groupsService as unknown as GroupsService,
    usersService as unknown as UsersService,
    notificationsService as unknown as NotificationsService,
    personalRepo as unknown as Repository<PersonalDebtReminderEntity>
  );
  return { service, insertQuery, personalRepo, groupsService, notificationsService };
}

// Bình nợ An 100k, Chi nợ An 300k, Dũng nợ An 100k; Chi còn nợ Bình (không liên quan An).
const SUGGESTIONS = [
  { fromMemberId: 'm-binh', toMemberId: 'm-an', amount: '100000' },
  { fromMemberId: 'm-chi', toMemberId: 'm-an', amount: '300000' },
  { fromMemberId: 'm-chi', toMemberId: 'm-binh', amount: '50000' },
  { fromMemberId: 'm-dung', toMemberId: 'm-an', amount: '100000' }
];

describe('DebtRemindersService.listDebtors', () => {
  it('chỉ lấy người nợ mình, nhiều tiền trước, bằng tiền thì theo memberId; cắt trang và đếm tổng', async () => {
    const { service } = makePersonalHarness(SUGGESTIONS);

    const page1 = await service.listDebtors(AN, 1, 2, NOW);
    const page2 = await service.listDebtors(AN, 2, 2, NOW);

    expect(page1.items.map((i) => i.memberId)).toEqual(['m-chi', 'm-binh']);
    expect(page2.items.map((i) => i.memberId)).toEqual(['m-dung']);
    expect(page1).toMatchObject({ page: 1, limit: 2, total: 3 });
    expect(page1.items[1]).toEqual({
      memberId: 'm-binh',
      displayName: 'Bình',
      avatarUrl: 'https://a/b.png',
      amount: '100000',
      remindedToday: false
    });
  });

  it('đánh cờ remindedToday theo các dòng hôm nay của chính mình', async () => {
    const { service, personalRepo } = makePersonalHarness(SUGGESTIONS, { remindedToday: ['u-chi'] });

    const page = await service.listDebtors(AN, 1, 20, NOW);

    expect(page.items.map((i) => [i.memberId, i.remindedToday])).toEqual([
      ['m-chi', true],
      ['m-binh', false],
      ['m-dung', false]
    ]);
    const [[query]] = personalRepo.find.mock.calls as [[{ where: Record<string, unknown> }]];
    expect(query.where).toMatchObject({ creditorUserId: 'u-an', sentOn: '2026-11-13' });
  });

  it('không ai nợ mình: trang rỗng, không truy vấn bảng nhắc', async () => {
    const { service, personalRepo } = makePersonalHarness([]);

    await expect(service.listDebtors(AN, 1, 20, NOW)).resolves.toEqual({ items: [], page: 1, limit: 20, total: 0 });
    expect(personalRepo.find).not.toHaveBeenCalled();
  });
});

describe('DebtRemindersService.remindDebtors', () => {
  it('phân loại sent / alreadyReminded / notOwing (gồm chính mình và người không nợ mình)', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi'] });

    const result = await service.remindDebtors(AN, { debtorMemberIds: ['m-chi', 'm-binh', 'm-an', 'm-x'] }, NOW);

    expect(result).toEqual({ sent: ['m-chi'], alreadyReminded: ['m-binh'], notOwing: ['m-an', 'm-x'] });
    expect(insertQuery.values).toHaveBeenCalledWith([
      {
        creditorMemberId: 'm-an',
        debtorMemberId: 'm-chi',
        creditorUserId: 'u-an',
        debtorUserId: 'u-chi',
        sentOn: '2026-11-13'
      },
      {
        creditorMemberId: 'm-an',
        debtorMemberId: 'm-binh',
        creditorUserId: 'u-an',
        debtorUserId: 'u-binh',
        sentOn: '2026-11-13'
      }
    ]);
  });

  it('all = true lấy mọi người đang nợ mình, kể cả ngoài trang đầu', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi', 'm-binh', 'm-dung'] });

    const result = await service.remindDebtors(AN, { all: true }, NOW);

    expect(result).toEqual({ sent: ['m-chi', 'm-binh', 'm-dung'], alreadyReminded: [], notOwing: [] });
    expect(insertQuery.values).toHaveBeenCalledTimes(1);
  });

  it('gửi thông báo theo mẫu cho người vừa được ghi, sau commit', async () => {
    const { service, notificationsService } = makePersonalHarness(SUGGESTIONS, { fresh: ['m-chi'] });

    await service.remindDebtors(AN, { debtorMemberIds: ['m-chi'] }, NOW);

    const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
    await expect(build()).resolves.toEqual([
      {
        type: 'DEBT_REMINDER',
        recipientIds: ['u-chi'],
        title: 'Nhắc nợ',
        body: 'An nhắc bạn trả 300.000đ trong nhóm Phòng 302.',
        data: { type: 'DEBT_REMINDER', groupId: GROUP_ID }
      }
    ]);
  });

  it('không ai được ghi mới thì không gửi gì', async () => {
    const { service, notificationsService } = makePersonalHarness(SUGGESTIONS, { fresh: [] });

    await service.remindDebtors(AN, { debtorMemberIds: ['m-chi'] }, NOW);

    expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('không ai trong yêu cầu còn nợ mình: không INSERT', async () => {
    const { service, insertQuery } = makePersonalHarness(SUGGESTIONS);

    const result = await service.remindDebtors(AN, { debtorMemberIds: ['m-x'] }, NOW);

    expect(result).toEqual({ sent: [], alreadyReminded: [], notOwing: ['m-x'] });
    expect(insertQuery.execute).not.toHaveBeenCalled();
  });

  it.each([
    ['cả hai trường', { all: true, debtorMemberIds: ['m-chi'] }],
    ['không trường nào', {}]
  ])('từ chối body có %s', async (_label, dto) => {
    const { service } = makePersonalHarness(SUGGESTIONS);

    await expect(service.remindDebtors(AN, dto, NOW)).rejects.toBeInstanceOf(BadRequestException);
  });

  it('kiểm nhóm còn ghi được trước khi nhắc', async () => {
    const { service, groupsService } = makePersonalHarness(SUGGESTIONS);
    groupsService.assertGroupWritable.mockRejectedValue(new Error('Nhóm đã lưu trữ, không thể chỉnh sửa'));

    await expect(service.remindDebtors(AN, { all: true }, NOW)).rejects.toThrow('Nhóm đã lưu trữ');
  });
});
