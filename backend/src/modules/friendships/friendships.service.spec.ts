/* eslint-disable @typescript-eslint/unbound-method */
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from '../../common/exceptions/business.exception';
import { UsersService } from '../users/users.service';
import { FriendRequestEntity } from './entities/friend-request.entity';
import { FriendshipEntity } from './entities/friendship.entity';
import { FriendshipsService } from './friendships.service';
import { FriendNotificationDispatcher } from './interfaces/friend-notification-dispatcher.interface';

function makeQueryBuilder<T>(result: { many?: T[]; one?: T | null }) {
  return {
    where: jest.fn().mockReturnThis(),
    andWhere: jest.fn().mockReturnThis(),
    getMany: jest.fn().mockResolvedValue(result.many ?? []),
    getOne: jest.fn().mockResolvedValue(result.one ?? null)
  };
}

function makeRequest(overrides: Partial<FriendRequestEntity> = {}): FriendRequestEntity {
  return Object.assign(new FriendRequestEntity(), {
    id: 'req-1',
    senderId: 'user-a',
    receiverId: 'user-b',
    status: 'PENDING',
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    respondedAt: null,
    ...overrides
  });
}

describe('FriendshipsService', () => {
  let service: FriendshipsService;
  let friendshipRepo: jest.Mocked<Repository<FriendshipEntity>>;
  let friendRequestRepo: jest.Mocked<Repository<FriendRequestEntity>>;
  let usersService: jest.Mocked<UsersService>;
  let notificationDispatcher: jest.Mocked<FriendNotificationDispatcher>;

  beforeEach(() => {
    friendshipRepo = {
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn((entity) => entity as FriendshipEntity),
      save: jest.fn(),
      delete: jest.fn(),
      createQueryBuilder: jest.fn()
    } as unknown as jest.Mocked<Repository<FriendshipEntity>>;

    friendRequestRepo = {
      find: jest.fn(),
      findOne: jest.fn(),
      create: jest.fn((entity) => entity as FriendRequestEntity),
      save: jest.fn((entity) => Promise.resolve(entity as FriendRequestEntity)),
      createQueryBuilder: jest.fn()
    } as unknown as jest.Mocked<Repository<FriendRequestEntity>>;

    usersService = {
      findByIds: jest.fn().mockResolvedValue([]),
      getPublicProfile: jest.fn().mockResolvedValue({})
    } as unknown as jest.Mocked<UsersService>;
    notificationDispatcher = { notifyFriendRequestCreated: jest.fn() };

    service = new FriendshipsService(friendshipRepo, friendRequestRepo, usersService, notificationDispatcher);
  });

  afterEach(() => jest.restoreAllMocks());

  it('từ chối khi tự gửi lời mời kết bạn cho chính mình', async () => {
    await expect(service.sendRequest('user-a', 'user-a')).rejects.toThrow(BusinessException);
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });

  it('từ chối gửi lời mời trùng khi đã có lời mời đang chờ xử lý', async () => {
    friendRequestRepo.createQueryBuilder.mockReturnValue(
      makeQueryBuilder({ one: makeRequest() }) as unknown as ReturnType<
        Repository<FriendRequestEntity>['createQueryBuilder']
      >
    );

    await expect(service.sendRequest('user-a', 'user-b')).rejects.toThrow(BusinessException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });

  it('từ chối gửi lời mời cho người đã là bạn bè', async () => {
    friendshipRepo.count.mockResolvedValue(1);

    await expect(service.sendRequest('user-a', 'user-b')).rejects.toThrow(BusinessException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
  });

  it('gửi đúng một thông báo khi tạo lời mời kết bạn thành công', async () => {
    friendRequestRepo.createQueryBuilder.mockReturnValue(
      makeQueryBuilder({ one: null }) as unknown as ReturnType<Repository<FriendRequestEntity>['createQueryBuilder']>
    );

    await service.sendRequest('user-a', 'user-b');

    expect(notificationDispatcher.notifyFriendRequestCreated).toHaveBeenCalledTimes(1);
    expect(notificationDispatcher.notifyFriendRequestCreated).toHaveBeenCalledWith('user-a', 'user-b');
  });

  it('chấp nhận lời mời sẽ tạo dòng bạn bè với id đã được chuẩn hóa', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-b', receiverId: 'user-a' }));

    await service.acceptRequest('user-a', 'req-1');

    expect(friendRequestRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ACCEPTED' }));
    expect(friendshipRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ userLowId: 'user-a', userHighId: 'user-b' })
    );
  });

  it('chuẩn hóa cặp id đúng thứ tự dù người chấp nhận có id lớn hơn hay nhỏ hơn người gửi', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-z', receiverId: 'user-a' }));

    await service.acceptRequest('user-a', 'req-1');

    expect(friendshipRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ userLowId: 'user-a', userHighId: 'user-z' })
    );
  });

  it('từ chối khi người chấp nhận không phải là người nhận lời mời', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-a', receiverId: 'user-b' }));

    await expect(service.acceptRequest('user-c', 'req-1')).rejects.toThrow(ForbiddenException);
    expect(friendshipRepo.save).not.toHaveBeenCalled();
  });

  it('ca biên: chấp nhận một lời mời không tồn tại sẽ báo không tìm thấy', async () => {
    friendRequestRepo.findOne.mockResolvedValue(null);

    await expect(service.acceptRequest('user-a', 'req-missing')).rejects.toThrow(NotFoundException);
    expect(friendshipRepo.save).not.toHaveBeenCalled();
  });

  it('ca biên: chấp nhận một lời mời đã được xử lý trước đó (không còn PENDING)', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ status: 'ACCEPTED' }));

    await expect(service.acceptRequest('user-b', 'req-1')).rejects.toThrow(BusinessException);
    expect(friendshipRepo.save).not.toHaveBeenCalled();
  });

  it('ca biên: từ chối một lời mời không tồn tại sẽ báo không tìm thấy', async () => {
    friendRequestRepo.findOne.mockResolvedValue(null);

    await expect(service.declineRequest('user-a', 'req-missing')).rejects.toThrow(NotFoundException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
  });

  it('ca biên: từ chối một lời mời đã được xử lý trước đó (không còn PENDING)', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ status: 'REJECTED' }));

    await expect(service.declineRequest('user-b', 'req-1')).rejects.toThrow(BusinessException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
  });

  it('ca biên: từ chối lời mời bởi người không phải người nhận', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-a', receiverId: 'user-b' }));

    await expect(service.declineRequest('user-c', 'req-1')).rejects.toThrow(ForbiddenException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
  });

  it('xóa bạn bè không gửi bất kỳ thông báo nào', async () => {
    await service.removeFriend('user-a', 'user-b');

    expect(friendshipRepo.delete).toHaveBeenCalledWith({ userLowId: 'user-a', userHighId: 'user-b' });
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });

  it('xóa bạn bè chuẩn hóa cặp id đúng thứ tự dù truyền vào theo chiều nào', async () => {
    await service.removeFriend('user-z', 'user-a');

    expect(friendshipRepo.delete).toHaveBeenCalledWith({ userLowId: 'user-a', userHighId: 'user-z' });
  });

  it('xem trước link kết bạn trả về đúng hồ sơ công khai của người đó', async () => {
    usersService.getPublicProfile.mockResolvedValue({
      id: 'user-b',
      displayName: 'Người B',
      avatarUrl: null
    });

    const preview = await service.getFriendLinkPreview('user-b');

    expect(usersService.getPublicProfile).toHaveBeenCalledWith('user-b');
    expect(preview).toEqual({ id: 'user-b', displayName: 'Người B', avatarUrl: null });
  });

  it('xóa bạn bè chỉ xóa đúng dòng friendships, không đụng tới nhóm hay công nợ', async () => {
    // FriendshipsService không được tiêm GroupsService/BalanceChecker (xem
    // friendships.module.ts), nên về mặt kiến trúc không có cách nào để xóa
    // bạn bè làm thay đổi số dư nhóm. Bài test này chốt lại hành vi ở tầng
    // service: chỉ có duy nhất một lệnh xóa trên friendshipRepo được gọi.
    await service.removeFriend('user-a', 'user-b');

    expect(friendshipRepo.delete).toHaveBeenCalledTimes(1);
    expect(friendshipRepo.save).not.toHaveBeenCalled();
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
    expect(usersService.findByIds).not.toHaveBeenCalled();
  });
});
