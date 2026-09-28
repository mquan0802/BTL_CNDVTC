import { Injectable, Logger } from '@nestjs/common';
import { FriendNotificationDispatcher } from '../interfaces/friend-notification-dispatcher.interface';

/**
 * TODO(G3-3): thay bằng cài đặt đẩy job vào hàng đợi thật khi worker thông
 * báo xong. Cài đặt này chỉ ghi log, KHÔNG gửi thông báo thật cho ai.
 */
@Injectable()
export class NoopFriendNotificationDispatcher implements FriendNotificationDispatcher {
  private readonly logger = new Logger(NoopFriendNotificationDispatcher.name);

  notifyFriendRequestCreated(senderId: string, receiverId: string): Promise<void> {
    this.logger.debug(`[noop] Lời mời kết bạn ${senderId} -> ${receiverId} (chưa có hàng đợi thật)`);
    return Promise.resolve();
  }
}
