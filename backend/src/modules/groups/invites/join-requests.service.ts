import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from '../../../common/exceptions/business.exception';
import { UsersService } from '../../users/users.service';
import { GroupErrorCode } from '../constants/group-error-code.constant';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { InviteErrorCode } from './constants/invite-error-code.constant';
import { GroupJoinRequestEntity } from './entities/group-join-request.entity';
import type { JoinRequestView } from './interfaces/invite.interface';
import { JOIN_REQUEST_NOTIFIER, JoinRequestNotifier } from './interfaces/join-request-notifier.interface';

/** Vòng đời yêu cầu vào nhóm gửi qua deep link (Mục 7.2). */
@Injectable()
export class JoinRequestsService {
  constructor(
    @InjectRepository(GroupJoinRequestEntity) private readonly requestRepo: Repository<GroupJoinRequestEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly groupsService: GroupsService,
    private readonly usersService: UsersService,
    @Inject(JOIN_REQUEST_NOTIFIER) private readonly notifier: JoinRequestNotifier
  ) {}

  async create(groupId: string, userId: string): Promise<GroupJoinRequestEntity> {
    await this.groupsService.assertGroupWritable(groupId);

    if (await this.groupsService.getMembership(groupId, userId)) {
      throw new BusinessException(GroupErrorCode.ALREADY_MEMBER, 'Bạn đã là thành viên của nhóm này');
    }

    const pending = await this.requestRepo.findOne({ where: { groupId, userId, status: 'PENDING' } });
    if (pending) {
      throw new BusinessException(
        InviteErrorCode.JOIN_REQUEST_ALREADY_PENDING,
        'Bạn đã gửi yêu cầu vào nhóm này, đang chờ trưởng nhóm duyệt'
      );
    }

    const request = await this.requestRepo.save(this.requestRepo.create({ groupId, userId, status: 'PENDING' }));

    const owner = await this.memberRepo.findOne({ where: { groupId, role: GroupMemberRole.OWNER, leftAt: IsNull() } });
    if (owner) {
      await this.notifier.notifyJoinRequestCreated(groupId, userId, owner.userId);
    }

    return request;
  }

  async listPending(groupId: string): Promise<JoinRequestView[]> {
    const requests = await this.requestRepo.find({
      where: { groupId, status: 'PENDING' },
      order: { createdAt: 'ASC' }
    });
    const users = await this.usersService.findByIds(requests.map((r) => r.userId));
    const usersById = new Map(users.map((u) => [u.id, u]));

    return requests.flatMap((request) => {
      const user = usersById.get(request.userId);
      return user ? [{ id: request.id, user, createdAt: request.createdAt }] : [];
    });
  }

  @Transactional()
  async approve(groupId: string, requestId: string, ownerUserId: string): Promise<void> {
    const request = await this.findPending(groupId, requestId);
    await this.groupsService.assertGroupWritable(groupId);

    // Người gửi có thể đã vào nhóm bằng mã QR trong lúc chờ — không thêm lần hai.
    // Actor là trưởng nhóm duyệt (ownerUserId), không phải người được duyệt.
    if (!(await this.groupsService.getMembership(groupId, request.userId))) {
      await this.groupsService.addMember(groupId, request.userId, ownerUserId);
    }

    await this.respond(request, 'APPROVED', ownerUserId);
  }

  async reject(groupId: string, requestId: string, ownerUserId: string): Promise<void> {
    const request = await this.findPending(groupId, requestId);
    await this.respond(request, 'REJECTED', ownerUserId);
  }

  /** Người gửi đã vào thẳng bằng mã QR — dọn yêu cầu đang chờ để trưởng nhóm không phải xử lý. */
  async markApprovedOnDirectJoin(groupId: string, userId: string): Promise<void> {
    await this.requestRepo.update(
      { groupId, userId, status: 'PENDING' },
      { status: 'APPROVED', respondedAt: new Date() }
    );
  }

  private async findPending(groupId: string, requestId: string): Promise<GroupJoinRequestEntity> {
    const request = await this.requestRepo.findOne({ where: { id: requestId, groupId } });
    if (!request) {
      throw new NotFoundException('Không tìm thấy yêu cầu vào nhóm');
    }
    if (request.status !== 'PENDING') {
      throw new BusinessException(InviteErrorCode.JOIN_REQUEST_NOT_PENDING, 'Yêu cầu này đã được xử lý');
    }
    return request;
  }

  private async respond(
    request: GroupJoinRequestEntity,
    status: 'APPROVED' | 'REJECTED',
    ownerUserId: string
  ): Promise<void> {
    request.status = status;
    request.respondedAt = new Date();
    request.respondedBy = ownerUserId;
    await this.requestRepo.save(request);
  }
}
