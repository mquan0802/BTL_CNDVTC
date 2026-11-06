import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../users/users.service';
import { NotificationsFriendNotificationDispatcher } from './notifications-friend-notification-dispatcher.provider';

type NotifyMock = jest.Mock<void, [() => Promise<EnqueueInput[]>]>;

describe('NotificationsFriendNotificationDispatcher', () => {
  let notifications: { notifyAfterCommit: NotifyMock };
  let users: { findByIds: jest.Mock };
  let dispatcher: NotificationsFriendNotificationDispatcher;

  beforeEach(() => {
    notifications = { notifyAfterCommit: jest.fn() as NotifyMock };
    users = { findByIds: jest.fn().mockResolvedValue([{ id: 'sender', displayName: 'An', avatarUrl: null }]) };
    dispatcher = new NotificationsFriendNotificationDispatcher(
      notifications as unknown as NotificationsService,
      users as unknown as UsersService
    );
  });

  it('trả về ngay, không chờ thông báo — người gửi lời mời không phải ngồi chờ Google', async () => {
    await expect(dispatcher.notifyFriendRequestCreated('sender', 'receiver')).resolves.toBeUndefined();

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(users.findByIds).not.toHaveBeenCalled(); // tra tên nằm TRONG thunk, chưa chạy ở điểm gọi
  });

  it('thunk dựng thông báo FRIEND_REQUEST cho người nhận, nội dung có tên người gửi', async () => {
    await dispatcher.notifyFriendRequestCreated('sender', 'receiver');
    const [build] = notifications.notifyAfterCommit.mock.calls[0];

    expect(await build()).toEqual([
      {
        type: 'FRIEND_REQUEST',
        recipientIds: ['receiver'],
        title: 'Lời mời kết bạn mới',
        body: 'An muốn kết bạn với bạn',
        data: { type: 'FRIEND_REQUEST', senderId: 'sender' }
      }
    ]);
  });

  it('không tra được tên người gửi vẫn dựng được thông báo', async () => {
    users.findByIds.mockResolvedValue([]);
    await dispatcher.notifyFriendRequestCreated('sender', 'receiver');
    const [build] = notifications.notifyAfterCommit.mock.calls[0];

    expect((await build())[0].body).toBe('Ai đó muốn kết bạn với bạn');
  });
});
