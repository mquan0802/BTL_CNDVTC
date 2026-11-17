import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { DataSource, Repository } from 'typeorm';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { FriendDebtService } from './friend-debt.service';

const ME = '00000000-0000-0000-0000-000000000001';
const ZERO_FRIEND = '00000000-0000-0000-0000-000000000010';
const FIRST_FRIEND = '00000000-0000-0000-0000-000000000020';
const SECOND_FRIEND = '00000000-0000-0000-0000-000000000030';

describe('FriendDebtService.list', () => {
  it('cộng kết quả SQL chính xác và không bỏ qua bạn có nợ sau khi lọc bạn net 0', async () => {
    const candidates = [
      { friendId: ZERO_FRIEND, displayName: 'Zero', avatarUrl: null },
      { friendId: FIRST_FRIEND, displayName: 'First', avatarUrl: null },
      { friendId: SECOND_FRIEND, displayName: 'Second', avatarUrl: null }
    ];
    const query = jest.fn((sql: string, parameters: unknown[]) => {
      if (sql.includes('FROM friendships f')) {
        const after = parameters[1] as string;
        const limit = parameters[2] as number;
        return candidates.filter((candidate) => candidate.friendId > after).slice(0, limit);
      }
      if (sql.includes('JOIN expenses e')) {
        return [
          { friendId: FIRST_FRIEND, amount: '100' },
          { friendId: SECOND_FRIEND, amount: '40' }
        ];
      }
      if (sql.includes('JOIN settlements s')) return [{ friendId: FIRST_FRIEND, amount: '-25' }];
      if (sql.includes('SELECT DISTINCT other.user_id AS "friendId"')) {
        return [
          { friendId: FIRST_FRIEND, groupId: 'group-1', groupName: 'Nhóm 1' },
          { friendId: SECOND_FRIEND, groupId: 'group-2', groupName: 'Nhóm 2' }
        ];
      }
      throw new Error(`Unexpected SQL in test: ${sql}`);
    });
    const service = new FriendDebtService(
      { query } as unknown as DataSource,
      {} as Repository<PersonalDebtReminderEntity>,
      {} as NotificationsService
    );

    const firstPage = await service.list(ME, 1);
    const secondPage = await service.list(ME, 1, firstPage.nextCursor);

    expect(firstPage.items.map((item) => [item.friendId, item.netAmount])).toEqual([[FIRST_FRIEND, '75']]);
    expect(firstPage.nextCursor).toBe(FIRST_FRIEND);
    expect(secondPage.items.map((item) => [item.friendId, item.netAmount])).toEqual([[SECOND_FRIEND, '40']]);
    expect(secondPage.nextCursor).toBeNull();
    expect(query).toHaveBeenCalledWith(expect.stringContaining('JOIN settlements s'), [
      ME,
      [ZERO_FRIEND, FIRST_FRIEND, SECOND_FRIEND]
    ]);
  });
});

describe('FriendDebtService.remind', () => {
  function makeReminderHarness(opts: { friendship?: boolean; netAmount?: string; inserted?: boolean } = {}) {
    const insertBuilder = {
      insert: jest.fn().mockReturnThis(),
      values: jest.fn().mockReturnThis(),
      orIgnore: jest.fn().mockReturnThis(),
      returning: jest.fn().mockReturnThis(),
      execute: jest.fn().mockResolvedValue({ raw: opts.inserted === false ? [] : [{ creditor_user_id: ME }] })
    };
    const reminderRepo = { createQueryBuilder: jest.fn(() => insertBuilder) };
    const query = jest.fn((sql: string) => {
      if (sql.includes('SELECT EXISTS')) return [{ exists: opts.friendship ?? true }];
      if (sql.includes('JOIN expenses e')) return [{ friendId: FIRST_FRIEND, amount: opts.netAmount ?? '100' }];
      if (sql.includes('JOIN settlements s')) return [{ friendId: FIRST_FRIEND, amount: '0' }];
      if (sql.includes('FROM group_members mine')) {
        return [{ creditorMemberId: 'member-me', debtorMemberId: 'member-friend' }];
      }
      if (sql.includes('SELECT id, username FROM users')) return [{ id: ME, username: 'An' }];
      throw new Error(`Unexpected SQL in test: ${sql}`);
    });
    const notifications = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
    const service = new FriendDebtService(
      { query } as unknown as DataSource,
      reminderRepo as unknown as Repository<PersonalDebtReminderEntity>,
      notifications as unknown as NotificationsService
    );
    return { service, insertBuilder, reminderRepo, notifications };
  }

  it('nhắc bạn đang nợ và thông báo quay về hồ sơ người nhắc', async () => {
    const { service, insertBuilder, notifications } = makeReminderHarness();

    await service.remind(ME, FIRST_FRIEND);

    expect(insertBuilder.values).toHaveBeenCalledWith(
      expect.objectContaining({
        creditorMemberId: 'member-me',
        debtorMemberId: 'member-friend',
        creditorUserId: ME,
        debtorUserId: FIRST_FRIEND
      })
    );
    const [build] = notifications.notifyAfterCommit.mock.calls[0];
    const [input] = await build();
    expect(input.recipientIds).toEqual([FIRST_FRIEND]);
    expect(input.data).toEqual({ type: 'DEBT_REMINDER', friendId: ME });
  });

  it('chặn người ngoài danh sách bạn và bạn không còn nợ', async () => {
    const noFriend = makeReminderHarness({ friendship: false });
    await expect(noFriend.service.remind(ME, FIRST_FRIEND)).rejects.toBeInstanceOf(ForbiddenException);
    expect(noFriend.reminderRepo.createQueryBuilder).not.toHaveBeenCalled();

    const noDebt = makeReminderHarness({ netAmount: '0' });
    await expect(noDebt.service.remind(ME, FIRST_FRIEND)).rejects.toBeInstanceOf(BadRequestException);
    expect(noDebt.reminderRepo.createQueryBuilder).not.toHaveBeenCalled();
  });

  it('trả 429 nếu cặp tài khoản đã được nhắc trong ngày', async () => {
    const { service, notifications } = makeReminderHarness({ inserted: false });

    await expect(service.remind(ME, FIRST_FRIEND)).rejects.toMatchObject({ status: 429 });
    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });
});
