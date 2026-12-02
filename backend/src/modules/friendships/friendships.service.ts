import { ForbiddenException, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BusinessException } from '../../common/exceptions/business.exception';
import type { UserSummary } from '../users/interfaces';
import { UsersService } from '../users/users.service';
import { FriendRequestEntity } from './entities/friend-request.entity';
import { FriendshipEntity } from './entities/friendship.entity';
import {
  FRIEND_NOTIFICATION_DISPATCHER,
  FriendNotificationDispatcher
} from './interfaces/friend-notification-dispatcher.interface';

@Injectable()
export class FriendshipsService {
  constructor(
    @InjectRepository(FriendshipEntity)
    private readonly friendshipRepo: Repository<FriendshipEntity>,
    @InjectRepository(FriendRequestEntity)
    private readonly friendRequestRepo: Repository<FriendRequestEntity>,
    private readonly usersService: UsersService,
    @Inject(FRIEND_NOTIFICATION_DISPATCHER)
    private readonly notificationDispatcher: FriendNotificationDispatcher
  ) {}

  /** Gửi lời mời kết bạn trực tiếp bằng userId (Mục 7.2). */
  async sendRequest(senderId: string, receiverId: string): Promise<FriendRequestEntity> {
    if (senderId === receiverId) {
      throw new BusinessException('CANNOT_FRIEND_SELF', 'Không thể tự kết bạn với chính mình');
    }

    await this.usersService.getPublicProfile(receiverId); // 404 nếu người nhận không tồn tại

    if (await this.areFriends(senderId, receiverId)) {
      throw new BusinessException('ALREADY_FRIENDS', 'Hai người đã là bạn bè');
    }

    const existingPending = await this.findPendingBetween(senderId, receiverId);
    // Người kia đã mời mình trước → hai bên cùng muốn kết bạn: chấp nhận luôn lời mời đó thay vì báo trùng.
    if (existingPending?.senderId === receiverId) {
      await this.acceptRequest(senderId, existingPending.id);
      return Object.assign(existingPending, { status: 'ACCEPTED' as const });
    }
    if (existingPending) {
      throw new BusinessException(
        'FRIEND_REQUEST_ALREADY_PENDING',
        'Đã có lời mời kết bạn đang chờ xử lý giữa hai người'
      );
    }

    const request = await this.friendRequestRepo.save(
      this.friendRequestRepo.create({ senderId, receiverId, status: 'PENDING' })
    );

    await this.notificationDispatcher.notifyFriendRequestCreated(senderId, receiverId);

    return request;
  }

  /** Lời mời đang chờ mà `userId` là người nhận. */
  async listIncomingRequests(userId: string): Promise<FriendRequestEntity[]> {
    return this.friendRequestRepo.find({
      where: { receiverId: userId, status: 'PENDING' },
      order: { createdAt: 'DESC' }
    });
  }

  /**
   * Bấm "Chấp nhận" hai lần (double tap, mạng gửi lại) phải ra cùng một kết quả: chỉ request nào chuyển được
   * PENDING → ACCEPTED (UPDATE có điều kiện) mới tạo dòng bạn bè; request đến sau thấy đã ACCEPTED thì trả thành công.
   */
  async acceptRequest(userId: string, requestId: string): Promise<void> {
    const request = await this.findRequestAsReceiver(userId, requestId);
    if (request.status === 'ACCEPTED') return;
    if (request.status !== 'PENDING') throw this.notPending();

    const { affected } = await this.friendRequestRepo.update(
      { id: requestId, status: 'PENDING' },
      { status: 'ACCEPTED', respondedAt: new Date() }
    );
    if (affected !== 1) {
      const current = await this.friendRequestRepo.findOne({ where: { id: requestId } });
      if (current?.status === 'ACCEPTED') return;
      throw this.notPending();
    }

    const [userLowId, userHighId] = this.normalizePair(request.senderId, request.receiverId);
    await this.friendshipRepo
      .createQueryBuilder()
      .insert()
      .into(FriendshipEntity)
      .values({ userLowId, userHighId, friendDate: new Date() })
      .orIgnore()
      .execute();
  }

  async declineRequest(userId: string, requestId: string): Promise<void> {
    const request = await this.findPendingRequestAsReceiver(userId, requestId);

    request.status = 'REJECTED';
    request.respondedAt = new Date();
    await this.friendRequestRepo.save(request);
  }

  /**
   * Xem trước tài khoản khi quét QR/mở deep link kết bạn của họ.
   *
   * Tách riêng khỏi `UsersService.getPublicProfile` (dù gọi lại nó) để chỗ
   * này có sẵn một nơi thêm logic riêng cho luồng kết bạn qua link sau này
   * (ví dụ: kèm cờ `isFriend`, chặn xem link của người đã chặn mình...).
   */
  async getFriendLinkPreview(targetUserId: string): Promise<UserSummary> {
    return this.usersService.getPublicProfile(targetUserId);
  }

  /** Danh sách bạn đã kết, kèm thông tin cơ bản của người kia. */
  async listFriends(userId: string): Promise<Array<{ friend: UserSummary; friendDate: Date }>> {
    const rows = await this.friendshipRepo
      .createQueryBuilder('f')
      .where('f.user_low_id = :userId OR f.user_high_id = :userId', { userId })
      .getMany();

    const friendIds = rows.map((row) => (row.userLowId === userId ? row.userHighId : row.userLowId));
    const summaries = await this.usersService.findByIds(friendIds);
    const summaryById = new Map(summaries.map((summary) => [summary.id, summary]));

    return rows.flatMap((row) => {
      const friendId = row.userLowId === userId ? row.userHighId : row.userLowId;
      const friend = summaryById.get(friendId);
      return friend ? [{ friend, friendDate: row.friendDate }] : [];
    });
  }

  /** Xóa bạn im lặng — chỉ gỡ dòng `friendships`, không đụng nhóm/công nợ/thông báo (Mục 7.2). */
  async removeFriend(userId: string, otherUserId: string): Promise<void> {
    const [userLowId, userHighId] = this.normalizePair(userId, otherUserId);
    await this.friendshipRepo.delete({ userLowId, userHighId });
  }

  async areFriends(userIdA: string, userIdB: string): Promise<boolean> {
    const [userLowId, userHighId] = this.normalizePair(userIdA, userIdB);
    const count = await this.friendshipRepo.count({ where: { userLowId, userHighId } });
    return count > 0;
  }

  /** Dùng bởi G1-3 để gợi ý thêm bạn bè vào nhóm. */
  async listFriendIds(userId: string): Promise<string[]> {
    const rows = await this.friendshipRepo
      .createQueryBuilder('f')
      .where('f.user_low_id = :userId OR f.user_high_id = :userId', { userId })
      .getMany();

    return rows.map((row) => (row.userLowId === userId ? row.userHighId : row.userLowId));
  }

  private async findPendingRequestAsReceiver(userId: string, requestId: string): Promise<FriendRequestEntity> {
    const request = await this.findRequestAsReceiver(userId, requestId);
    if (request.status !== 'PENDING') throw this.notPending();
    return request;
  }

  private async findRequestAsReceiver(userId: string, requestId: string): Promise<FriendRequestEntity> {
    const request = await this.friendRequestRepo.findOne({ where: { id: requestId } });
    if (!request) {
      throw new NotFoundException('Lời mời kết bạn không tồn tại');
    }
    if (request.receiverId !== userId) {
      throw new ForbiddenException('Bạn không có quyền xử lý lời mời này');
    }
    return request;
  }

  private notPending(): BusinessException {
    return new BusinessException('FRIEND_REQUEST_NOT_PENDING', 'Lời mời này đã được xử lý');
  }

  private async findPendingBetween(userIdA: string, userIdB: string): Promise<FriendRequestEntity | null> {
    return this.friendRequestRepo
      .createQueryBuilder('r')
      .where('r.status = :status', { status: 'PENDING' })
      .andWhere('(r.sender_id = :a AND r.receiver_id = :b) OR (r.sender_id = :b AND r.receiver_id = :a)', {
        a: userIdA,
        b: userIdB
      })
      .getOne();
  }

  /** Chuẩn hóa cặp id để khớp CHECK (user_low_id < user_high_id) của DB. */
  private normalizePair(userIdA: string, userIdB: string): [string, string] {
    return userIdA < userIdB ? [userIdA, userIdB] : [userIdB, userIdA];
  }
}
