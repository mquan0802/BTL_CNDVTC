/**
 * Chưa có hạ tầng hàng đợi (BullMQ) trong repo. Module này chỉ khai interface
 * và tiêm một cài đặt no-op; G3-3 thay bằng cài đặt đẩy job thật khi worker
 * thông báo xong, không phải sửa FriendshipsService.
 */
export interface FriendNotificationDispatcher {
  /** Báo cho `receiverId` biết vừa có lời mời kết bạn mới từ `senderId`. */
  notifyFriendRequestCreated(senderId: string, receiverId: string): Promise<void>;
}

export const FRIEND_NOTIFICATION_DISPATCHER = Symbol('FRIEND_NOTIFICATION_DISPATCHER');
