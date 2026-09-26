import { Injectable, Logger } from '@nestjs/common';
import { JoinRequestNotifier } from '../interfaces/join-request-notifier.interface';

/** TODO(G3-3): thay bằng cài đặt đẩy job hàng đợi thật. Hiện chỉ ghi log. */
@Injectable()
export class NoopJoinRequestNotifier implements JoinRequestNotifier {
  private readonly logger = new Logger(NoopJoinRequestNotifier.name);

  notifyJoinRequestCreated(groupId: string, requesterId: string, ownerUserId: string): Promise<void> {
    this.logger.debug(`[noop] Yêu cầu vào nhóm ${groupId} từ ${requesterId}, báo cho ${ownerUserId}`);
    return Promise.resolve();
  }
}
