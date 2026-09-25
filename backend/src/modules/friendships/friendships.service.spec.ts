/* eslint-disable @typescript-eslint/unbound-method */
import { ForbiddenException } from '@nestjs/common';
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

  it('rejects sending a friend request to oneself', async () => {
    await expect(service.sendRequest('user-a', 'user-a')).rejects.toThrow(BusinessException);
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });

  it('rejects sending a duplicate request when one is already pending', async () => {
    friendRequestRepo.createQueryBuilder.mockReturnValue(
      makeQueryBuilder({ one: makeRequest() }) as unknown as ReturnType<
        Repository<FriendRequestEntity>['createQueryBuilder']
      >
    );

    await expect(service.sendRequest('user-a', 'user-b')).rejects.toThrow(BusinessException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });

  it('rejects sending a request to someone already a friend', async () => {
    friendshipRepo.count.mockResolvedValue(1);

    await expect(service.sendRequest('user-a', 'user-b')).rejects.toThrow(BusinessException);
    expect(friendRequestRepo.save).not.toHaveBeenCalled();
  });

  it('dispatches exactly one notification when a request is created', async () => {
    friendRequestRepo.createQueryBuilder.mockReturnValue(
      makeQueryBuilder({ one: null }) as unknown as ReturnType<Repository<FriendRequestEntity>['createQueryBuilder']>
    );

    await service.sendRequest('user-a', 'user-b');

    expect(notificationDispatcher.notifyFriendRequestCreated).toHaveBeenCalledTimes(1);
    expect(notificationDispatcher.notifyFriendRequestCreated).toHaveBeenCalledWith('user-a', 'user-b');
  });

  it('accepting a request creates a normalized friendship row', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-b', receiverId: 'user-a' }));

    await service.acceptRequest('user-a', 'req-1');

    expect(friendRequestRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ACCEPTED' }));
    expect(friendshipRepo.save).toHaveBeenCalledWith(
      expect.objectContaining({ userLowId: 'user-a', userHighId: 'user-b' })
    );
  });

  it('rejects accepting a request by someone who is not the receiver', async () => {
    friendRequestRepo.findOne.mockResolvedValue(makeRequest({ senderId: 'user-a', receiverId: 'user-b' }));

    await expect(service.acceptRequest('user-c', 'req-1')).rejects.toThrow(ForbiddenException);
    expect(friendshipRepo.save).not.toHaveBeenCalled();
  });

  it('removing a friend does not dispatch any notification', async () => {
    await service.removeFriend('user-a', 'user-b');

    expect(friendshipRepo.delete).toHaveBeenCalledWith({ userLowId: 'user-a', userHighId: 'user-b' });
    expect(notificationDispatcher.notifyFriendRequestCreated).not.toHaveBeenCalled();
  });
});
