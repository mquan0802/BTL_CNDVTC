/**
 * Chưa có hạ tầng hàng đợi (BullMQ). Module chỉ khai interface và tiêm cài đặt
 * no-op; G3-3 thay bằng cài đặt đẩy job thật mà không sửa JoinRequestsService.
 */
export interface JoinRequestNotifier {
  notifyJoinRequestCreated(groupId: string, requesterId: string, ownerUserId: string): Promise<void>;
}

export const JOIN_REQUEST_NOTIFIER = Symbol('JOIN_REQUEST_NOTIFIER');
