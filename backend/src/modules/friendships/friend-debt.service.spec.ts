import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { DataSource, Repository } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendDebtTotal } from 'src/modules/balances/friend-debts';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { FriendDebtService } from './friend-debt.service';
import { FriendshipsService } from './friendships.service';

const ME = '00000000-0000-0000-0000-000000000001';
const A = '00000000-0000-0000-0000-000000000020';
const B = '00000000-0000-0000-0000-000000000030';
const ZERO = '00000000-0000-0000-0000-000000000040';
const STRANGER = '00000000-0000-0000-0000-000000000050';

const total = (friendId: string, netAmount: string): FriendDebtTotal => ({
  friendId,
  netAmount,
  groups: [{ id: 'g-1', name: 'Nhóm 1', memberCount: 4, kind: 'GROUP', amount: netAmount }]
});

function makeHarness(
  opts: { totals?: FriendDebtTotal[]; friends?: string[]; remindedToday?: string[]; inserted?: boolean } = {}
) {
  const query = jest.fn((sql: string, params: unknown[]) => {
    if (sql.includes('AWAITING_CONFIRMATION')) return Promise.resolve([{ friendId: A, n: 2 }]);
    if (sql.includes('JOIN groups g'))
      return Promise.resolve([{ groupId: 'g-1', groupName: 'Nhóm 1', myMemberId: 'm-me' }]);
    if (sql.includes('avatar_url')) {
      return Promise.resolve(
        (params[0] as string[]).map((id) => ({ id, displayName: `Tên ${id.slice(-2)}`, avatarUrl: null }))
      );
    }
    if (sql.includes('FROM group_members mine')) {
      return Promise.resolve([{ creditorMemberId: 'm-me', debtorMemberId: 'm-friend' }]);
    }
    if (sql.includes('SELECT id, username FROM users')) return Promise.resolve([{ id: ME, username: 'An' }]);
    return Promise.reject(new Error(`SQL không mong đợi: ${sql}`));
  });
  const insertBuilder = {
    insert: jest.fn().mockReturnThis(),
    values: jest.fn().mockReturnThis(),
    orIgnore: jest.fn().mockReturnThis(),
    returning: jest.fn().mockReturnThis(),
    execute: jest.fn().mockResolvedValue({ raw: opts.inserted === false ? [] : [{ creditor_user_id: ME }] })
  };
  const reminderRepo = {
    find: jest.fn().mockResolvedValue((opts.remindedToday ?? []).map((debtorUserId) => ({ debtorUserId }))),
    createQueryBuilder: jest.fn(() => insertBuilder)
  };
  const notifications = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
  const balances = { computeFriendDebts: jest.fn().mockResolvedValue(opts.totals ?? []) };
  const friendIds = opts.friends ?? [A, B, ZERO];
  const friendships = {
    listFriendIds: jest.fn().mockResolvedValue(friendIds),
    areFriends: jest.fn((_me: string, other: string) => Promise.resolve(friendIds.includes(other)))
  };
  const service = new FriendDebtService(
    { query } as unknown as DataSource,
    reminderRepo as unknown as Repository<PersonalDebtReminderEntity>,
    notifications as unknown as NotificationsService,
    balances as unknown as BalancesService,
    friendships as unknown as FriendshipsService
  );
  return { service, insertBuilder, reminderRepo, notifications, balances };
}

describe('FriendDebtService.list', () => {
  it('chỉ bạn bè có số nợ khác 0; phân trang theo friendId không lặp, không sót; đánh dấu đã nhắc hôm nay', async () => {
    const { service, reminderRepo } = makeHarness({
      // Người lạ cùng nhóm cũng có dòng trong kết quả tính — phải bị lọc.
      totals: [total(B, '-40'), total(A, '75'), total(ZERO, '0'), total(STRANGER, '999')],
      remindedToday: [A]
    });

    const page1 = await service.list(ME, 1);
    const page2 = await service.list(ME, 1, page1.nextCursor ?? undefined);

    expect(page1.items).toEqual([
      {
        friendId: A,
        displayName: 'Tên 20',
        avatarUrl: null,
        netAmount: '75',
        sharedGroups: [{ id: 'g-1', name: 'Nhóm 1', kind: 'GROUP' }],
        remindedToday: true,
        awaitingMyConfirmation: 2
      }
    ]);
    expect(page1.nextCursor).toBe(A);
    expect(page2.items.map((i) => [i.friendId, i.netAmount, i.remindedToday])).toEqual([[B, '-40', false]]);
    expect(page2.nextCursor).toBeNull();
    expect(reminderRepo.find).toHaveBeenCalledWith({
      where: expect.objectContaining({ creditorUserId: ME }) as unknown
    });
  });

  it('không ai nợ ai: trang rỗng, không tra tên', async () => {
    const { service, reminderRepo } = makeHarness({ totals: [total(ZERO, '0')] });

    await expect(service.list(ME, 20)).resolves.toEqual({ items: [], nextCursor: null });
    expect(reminderRepo.find).not.toHaveBeenCalled();
  });
});

describe('FriendDebtService.remind', () => {
  it('nhắc bạn đang nợ; thông báo kèm số nợ và quay về hồ sơ người nhắc', async () => {
    const { service, insertBuilder, notifications } = makeHarness({ totals: [total(A, '100')] });

    await service.remind(ME, A);

    expect(insertBuilder.values).toHaveBeenCalledWith(
      expect.objectContaining({
        creditorMemberId: 'm-me',
        debtorMemberId: 'm-friend',
        creditorUserId: ME,
        debtorUserId: A
      })
    );
    const [build] = notifications.notifyAfterCommit.mock.calls[0];
    const [input] = await build();
    expect(input.recipientIds).toEqual([A]);
    expect(input.body).toContain('100');
    expect(input.data).toEqual({ type: 'DEBT_REMINDER', friendId: ME });
  });

  it('chặn người không phải bạn, và bạn không nợ mình (kể cả mình đang nợ bạn)', async () => {
    const stranger = makeHarness({ totals: [total(STRANGER, '100')] });
    await expect(stranger.service.remind(ME, STRANGER)).rejects.toBeInstanceOf(ForbiddenException);

    const iOwe = makeHarness({ totals: [total(A, '-100')] });
    await expect(iOwe.service.remind(ME, A)).rejects.toBeInstanceOf(BadRequestException);
    expect(iOwe.reminderRepo.createQueryBuilder).not.toHaveBeenCalled();
  });

  it('trả 429 nếu cặp tài khoản đã được nhắc trong ngày', async () => {
    const { service, notifications } = makeHarness({ totals: [total(A, '100')], inserted: false });

    await expect(service.remind(ME, A)).rejects.toMatchObject({ status: 429 });
    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });
});
