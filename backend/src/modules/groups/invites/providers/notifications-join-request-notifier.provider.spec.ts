import { Repository } from 'typeorm';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../../users/users.service';
import { GroupEntity } from '../../entities/group.entity';
import { NotificationsJoinRequestNotifier } from './notifications-join-request-notifier.provider';

type NotifyMock = jest.Mock<void, [() => Promise<EnqueueInput[]>]>;

describe('NotificationsJoinRequestNotifier', () => {
  let notifications: { notifyAfterCommit: NotifyMock };
  let users: { findByIds: jest.Mock };
  let groups: { findOne: jest.Mock };
  let notifier: NotificationsJoinRequestNotifier;

  beforeEach(() => {
    notifications = { notifyAfterCommit: jest.fn() as NotifyMock };
    users = { findByIds: jest.fn().mockResolvedValue([{ id: 'requester', displayName: 'An' }]) };
    groups = { findOne: jest.fn().mockResolvedValue({ id: 'g1', name: 'Đà Lạt' }) };
    notifier = new NotificationsJoinRequestNotifier(
      notifications as unknown as NotificationsService,
      users as unknown as UsersService,
      groups as unknown as Repository<GroupEntity>
    );
  });

  it('báo chủ nhóm GROUP_JOIN_REQUEST kèm groupId để bấm mở thẳng nhóm', async () => {
    await expect(notifier.notifyJoinRequestCreated('g1', 'requester', 'owner')).resolves.toBeUndefined();
    expect(users.findByIds).not.toHaveBeenCalled(); // tra cứu nằm trong thunk, lỗi tra không làm hỏng API xin vào nhóm

    const [build] = notifications.notifyAfterCommit.mock.calls[0];
    expect(await build()).toEqual([
      {
        type: 'GROUP_JOIN_REQUEST',
        recipientIds: ['owner'],
        title: 'Có người xin vào nhóm',
        body: 'An muốn vào nhóm "Đà Lạt"',
        data: { type: 'GROUP_JOIN_REQUEST', groupId: 'g1', requesterId: 'requester' }
      }
    ]);
  });

  it('không tra được tên vẫn dựng được thông báo', async () => {
    users.findByIds.mockResolvedValue([]);
    groups.findOne.mockResolvedValue(null);
    await notifier.notifyJoinRequestCreated('g1', 'requester', 'owner');
    const [build] = notifications.notifyAfterCommit.mock.calls[0];

    expect((await build())[0].body).toBe('Ai đó muốn vào nhóm của bạn');
  });
});
