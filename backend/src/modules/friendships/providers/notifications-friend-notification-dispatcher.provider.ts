import { Injectable } from '@nestjs/common';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../users/users.service';
import { FriendNotificationDispatcher } from '../interfaces/friend-notification-dispatcher.interface';

/** Cài đặt thật của `FriendNotificationDispatcher`, thay bản no-op (interface giữ nguyên). */
@Injectable()
export class NotificationsFriendNotificationDispatcher implements FriendNotificationDispatcher {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly usersService: UsersService
  ) {}

  notifyFriendRequestCreated(senderId: string, receiverId: string): Promise<void> {
    // Tra tên nằm TRONG thunk: lỗi tra cứu không được làm hỏng API gửi lời mời.
    this.notifications.notifyAfterCommit(async () => {
      const [sender] = await this.usersService.findByIds([senderId]);
      return [
        {
          type: 'FRIEND_REQUEST',
          recipientIds: [receiverId],
          title: 'Lời mời kết bạn mới',
          body: `${sender?.displayName ?? 'Ai đó'} muốn kết bạn với bạn`,
          data: { type: 'FRIEND_REQUEST', senderId }
        }
      ];
    });
    return Promise.resolve();
  }
}
