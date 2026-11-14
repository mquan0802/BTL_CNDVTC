import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../../users/users.service';
import { GroupEntity } from '../../entities/group.entity';
import { JoinRequestNotifier } from '../interfaces/join-request-notifier.interface';

/** Báo chủ nhóm có yêu cầu vào nhóm mới (hộp thư + push). Bấm thông báo mở nhóm, duyệt ở banner đầu màn. */
@Injectable()
export class NotificationsJoinRequestNotifier implements JoinRequestNotifier {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly usersService: UsersService,
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>
  ) {}

  notifyJoinRequestCreated(groupId: string, requesterId: string, ownerUserId: string): Promise<void> {
    // Tra tên nằm TRONG thunk: lỗi tra cứu không được làm hỏng API xin vào nhóm.
    this.notifications.notifyAfterCommit(async () => {
      const [[requester], group] = await Promise.all([
        this.usersService.findByIds([requesterId]),
        this.groupRepo.findOne({ where: { id: groupId } })
      ]);
      const body =
        requester && group ? `${requester.displayName} muốn vào nhóm "${group.name}"` : 'Ai đó muốn vào nhóm của bạn';
      return [
        {
          type: 'GROUP_JOIN_REQUEST',
          recipientIds: [ownerUserId],
          title: 'Có người xin vào nhóm',
          body,
          data: { type: 'GROUP_JOIN_REQUEST', groupId, requesterId }
        }
      ];
    });
    return Promise.resolve();
  }
}
