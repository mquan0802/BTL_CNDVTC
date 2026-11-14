/** Báo chủ nhóm khi có yêu cầu vào nhóm. Cài đặt: NotificationsJoinRequestNotifier (cổng thông báo chung). */
export interface JoinRequestNotifier {
  notifyJoinRequestCreated(groupId: string, requesterId: string, ownerUserId: string): Promise<void>;
}

export const JOIN_REQUEST_NOTIFIER = Symbol('JOIN_REQUEST_NOTIFIER');
