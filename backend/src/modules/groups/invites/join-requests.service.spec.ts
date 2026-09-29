/* eslint-disable @typescript-eslint/unbound-method, @typescript-eslint/no-unsafe-assignment */
import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from '../../../common/exceptions/business.exception';
import { UsersService } from '../../users/users.service';
import { GroupErrorCode } from '../constants/group-error-code.constant';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { GroupJoinRequestEntity } from './entities/group-join-request.entity';
import { JoinRequestNotifier } from './interfaces/join-request-notifier.interface';
import { JoinRequestsService } from './join-requests.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

function makeRequest(overrides: Partial<GroupJoinRequestEntity> = {}): GroupJoinRequestEntity {
  return Object.assign(new GroupJoinRequestEntity(), {
    id: 'req-1',
    groupId: 'group-1',
    userId: 'user-2',
    status: 'PENDING' as const,
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    respondedAt: null,
    respondedBy: null,
    ...overrides
  });
}

describe('JoinRequestsService', () => {
  let service: JoinRequestsService;
  let requestRepo: jest.Mocked<Repository<GroupJoinRequestEntity>>;
  let memberRepo: jest.Mocked<Repository<GroupMemberEntity>>;
  let groupsService: jest.Mocked<Pick<GroupsService, 'assertGroupWritable' | 'getMembership' | 'addMember'>>;
  let usersService: jest.Mocked<Pick<UsersService, 'findByIds'>>;
  let notifier: jest.Mocked<JoinRequestNotifier>;

  beforeEach(() => {
    requestRepo = {
      findOne: jest.fn().mockResolvedValue(null),
      find: jest.fn().mockResolvedValue([]),
      create: jest.fn((data: Partial<GroupJoinRequestEntity>) => Object.assign(new GroupJoinRequestEntity(), data)),
      save: jest.fn((entity: GroupJoinRequestEntity) => Promise.resolve({ ...entity, id: entity.id ?? 'req-new' })),
      update: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupJoinRequestEntity>>;
    memberRepo = {
      findOne: jest.fn().mockResolvedValue({ userId: 'owner-1' })
    } as unknown as jest.Mocked<Repository<GroupMemberEntity>>;
    groupsService = {
      assertGroupWritable: jest.fn().mockResolvedValue(undefined),
      getMembership: jest.fn().mockResolvedValue(null),
      addMember: jest.fn()
    };
    usersService = { findByIds: jest.fn().mockResolvedValue([]) };
    notifier = { notifyJoinRequestCreated: jest.fn() };

    service = new JoinRequestsService(
      requestRepo,
      memberRepo,
      groupsService as unknown as GroupsService,
      usersService as unknown as UsersService,
      notifier
    );
  });

  afterEach(() => jest.restoreAllMocks());

  describe('create', () => {
    it('tạo yêu cầu PENDING và báo cho trưởng nhóm', async () => {
      const result = await service.create('group-1', 'user-2');

      expect(requestRepo.save).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', userId: 'user-2', status: 'PENDING' })
      );
      expect(result.id).toBe('req-new');
      expect(notifier.notifyJoinRequestCreated).toHaveBeenCalledWith('group-1', 'user-2', 'owner-1');
    });

    it('từ chối khi đã là thành viên', async () => {
      groupsService.getMembership.mockResolvedValue({ id: 'member-2' } as GroupMemberEntity);

      await expect(service.create('group-1', 'user-2')).rejects.toMatchObject({
        errorCode: GroupErrorCode.ALREADY_MEMBER
      });
      expect(requestRepo.save).not.toHaveBeenCalled();
    });

    it('gửi lần hai khi đang có yêu cầu chờ → từ chối, không tạo bản ghi mới', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest());

      await expect(service.create('group-1', 'user-2')).rejects.toMatchObject({
        errorCode: 'JOIN_REQUEST_ALREADY_PENDING'
      });
      expect(requestRepo.save).not.toHaveBeenCalled();
    });

    it('nhóm đã lưu trữ → từ chối', async () => {
      groupsService.assertGroupWritable.mockRejectedValue(
        new BusinessException(GroupErrorCode.GROUP_ARCHIVED, 'archived')
      );

      await expect(service.create('group-1', 'user-2')).rejects.toMatchObject({
        errorCode: GroupErrorCode.GROUP_ARCHIVED
      });
      expect(requestRepo.save).not.toHaveBeenCalled();
    });
  });

  describe('listPending', () => {
    it('trả yêu cầu đang chờ kèm thông tin người gửi, bỏ người không còn tồn tại', async () => {
      requestRepo.find.mockResolvedValue([makeRequest(), makeRequest({ id: 'req-2', userId: 'ghost' })]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);

      const result = await service.listPending('group-1');

      expect(requestRepo.find).toHaveBeenCalledWith({
        where: { groupId: 'group-1', status: 'PENDING' },
        order: { createdAt: 'ASC' }
      });
      expect(result).toEqual([
        { id: 'req-1', user: { id: 'user-2', displayName: 'Bình', avatarUrl: null }, createdAt: expect.any(Date) }
      ]);
    });
  });

  describe('approve', () => {
    it('duyệt → thêm thành viên và đánh dấu APPROVED kèm người duyệt', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest());

      await service.approve('group-1', 'req-1', 'owner-1');

      expect(groupsService.addMember).toHaveBeenCalledWith('group-1', 'user-2', 'owner-1');
      expect(requestRepo.save).toHaveBeenCalledWith(
        expect.objectContaining({ status: 'APPROVED', respondedBy: 'owner-1', respondedAt: expect.any(Date) })
      );
    });

    it('người gửi đã thành thành viên bằng đường khác → chỉ đánh dấu APPROVED, không thêm lần hai', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest());
      groupsService.getMembership.mockResolvedValue({ id: 'member-2' } as GroupMemberEntity);

      await service.approve('group-1', 'req-1', 'owner-1');

      expect(groupsService.addMember).not.toHaveBeenCalled();
      expect(requestRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'APPROVED' }));
    });

    it('nhóm đã lưu trữ → từ chối, không thêm thành viên', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest());
      groupsService.assertGroupWritable.mockRejectedValue(
        new BusinessException(GroupErrorCode.GROUP_ARCHIVED, 'archived')
      );

      await expect(service.approve('group-1', 'req-1', 'owner-1')).rejects.toMatchObject({
        errorCode: GroupErrorCode.GROUP_ARCHIVED
      });
      expect(groupsService.addMember).not.toHaveBeenCalled();
    });

    it('yêu cầu đã xử lý → từ chối', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest({ status: 'REJECTED' }));

      await expect(service.approve('group-1', 'req-1', 'owner-1')).rejects.toMatchObject({
        errorCode: 'JOIN_REQUEST_NOT_PENDING'
      });
    });

    it('yêu cầu không thuộc nhóm này → không tìm thấy', async () => {
      requestRepo.findOne.mockResolvedValue(null);

      await expect(service.approve('group-1', 'req-x', 'owner-1')).rejects.toThrow(NotFoundException);
      expect(requestRepo.findOne).toHaveBeenCalledWith({ where: { id: 'req-x', groupId: 'group-1' } });
    });
  });

  describe('reject', () => {
    it('từ chối → đánh dấu REJECTED, không thêm thành viên', async () => {
      requestRepo.findOne.mockResolvedValue(makeRequest());

      await service.reject('group-1', 'req-1', 'owner-1');

      expect(groupsService.addMember).not.toHaveBeenCalled();
      expect(requestRepo.save).toHaveBeenCalledWith(
        expect.objectContaining({ status: 'REJECTED', respondedBy: 'owner-1' })
      );
    });
  });

  describe('markApprovedOnDirectJoin', () => {
    it('chuyển yêu cầu đang chờ của người đó sang APPROVED', async () => {
      await service.markApprovedOnDirectJoin('group-1', 'user-2');

      expect(requestRepo.update).toHaveBeenCalledWith(
        { groupId: 'group-1', userId: 'user-2', status: 'PENDING' },
        { status: 'APPROVED', respondedAt: expect.any(Date) }
      );
    });
  });
});
