import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { UsersService } from '../users/users.service';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { LedgerService } from '../ledger/ledger.service';
import { EnqueueInput, NotificationsService } from '../notifications/notifications.service';
import { BalanceChecker } from './interfaces/balance-checker.interface';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupSettingsEntity } from './entities/group-settings.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { GroupsService } from './groups.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

function makeGroup(overrides: Partial<GroupEntity> = {}): GroupEntity {
  return Object.assign(new GroupEntity(), {
    id: 'group-1',
    name: 'Du lịch Đà Lạt',
    avatarUrl: null,
    status: 'ACTIVE' as const,
    createdBy: 'user-1',
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

function makeSettings(overrides: Partial<GroupSettingsEntity> = {}): GroupSettingsEntity {
  return Object.assign(new GroupSettingsEntity(), {
    groupId: 'group-1',
    joinApproval: 'REQUIRED' as const,
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

function makeMember(overrides: Partial<GroupMemberEntity> = {}): GroupMemberEntity {
  return Object.assign(new GroupMemberEntity(), {
    id: 'member-1',
    groupId: 'group-1',
    userId: 'user-1',
    role: 'OWNER' as const,
    joinedAt: new Date('2026-01-01T00:00:00.000Z'),
    leftAt: null,
    ...overrides
  });
}

describe('GroupsService', () => {
  let service: GroupsService;
  let groupRepo: jest.Mocked<Repository<GroupEntity>>;
  let memberRepo: jest.Mocked<Repository<GroupMemberEntity>>;
  let settingsRepo: jest.Mocked<Repository<GroupSettingsEntity>>;
  let labelRepo: jest.Mocked<Repository<GroupLabelEntity>>;
  let labelMapRepo: jest.Mocked<Repository<GroupLabelMapEntity>>;
  let usersService: jest.Mocked<Pick<UsersService, 'findByIds'>>;
  let ledgerService: jest.Mocked<Pick<LedgerService, 'appendAfterCommit'>>;
  let notificationsService: { notifyAfterCommit: jest.Mock<void, [() => Promise<EnqueueInput[]>]> };
  let balanceChecker: jest.Mocked<BalanceChecker>;

  beforeEach(() => {
    groupRepo = {
      create: jest.fn((data: Partial<GroupEntity>) => Object.assign(new GroupEntity(), data)),
      save: jest.fn(),
      findOne: jest.fn(),
      findBy: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupEntity>>;
    memberRepo = {
      create: jest.fn((data: Partial<GroupMemberEntity>) => Object.assign(new GroupMemberEntity(), data)),
      save: jest.fn(),
      findOne: jest.fn(),
      find: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupMemberEntity>>;
    settingsRepo = {
      create: jest.fn((data: Partial<GroupSettingsEntity>) => Object.assign(new GroupSettingsEntity(), data)),
      save: jest.fn((s: GroupSettingsEntity) => Promise.resolve(s)),
      findOne: jest.fn().mockResolvedValue(makeSettings()),
      findBy: jest.fn().mockResolvedValue([makeSettings()])
    } as unknown as jest.Mocked<Repository<GroupSettingsEntity>>;
    labelRepo = { find: jest.fn().mockResolvedValue([]) } as unknown as jest.Mocked<Repository<GroupLabelEntity>>;
    labelMapRepo = { find: jest.fn().mockResolvedValue([]) } as unknown as jest.Mocked<Repository<GroupLabelMapEntity>>;
    usersService = { findByIds: jest.fn() };
    ledgerService = { appendAfterCommit: jest.fn() };
    notificationsService = { notifyAfterCommit: jest.fn<void, [() => Promise<EnqueueInput[]>]>() };
    balanceChecker = {
      assertAllZero: jest.fn(),
      assertMemberZero: jest.fn(),
      getBalances: jest.fn().mockResolvedValue({})
    };

    service = new GroupsService(
      groupRepo,
      memberRepo,
      settingsRepo,
      labelRepo,
      labelMapRepo,
      usersService as unknown as UsersService,
      ledgerService as unknown as LedgerService,
      balanceChecker,
      notificationsService as unknown as NotificationsService
    );
  });

  afterEach(() => jest.restoreAllMocks());

  describe('createGroup', () => {
    it('creates the group and an OWNER membership for the creator', async () => {
      const group = makeGroup();
      groupRepo.save.mockResolvedValue(group);
      groupRepo.findOne.mockResolvedValue(group);
      memberRepo.save.mockResolvedValue(makeMember());
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.createGroup('user-1', { name: 'Du lịch Đà Lạt' });

      expect(memberRepo.create).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', userId: 'user-1', role: 'OWNER' })
      );
      expect(result.myRole).toBe('OWNER');
      expect(result.members).toHaveLength(1);
    });
  });

  describe('listMyGroups', () => {
    it('returns only groups the user is currently an active member of', async () => {
      memberRepo.find.mockResolvedValue([makeMember({ groupId: 'group-1', role: 'MEMBER' })]);
      groupRepo.findBy.mockResolvedValue([makeGroup()]);
      balanceChecker.getBalances.mockResolvedValue({ 'member-1': '350000' });

      const result = await service.listMyGroups('user-1');

      expect(memberRepo.find).toHaveBeenCalled();
      expect(result).toEqual([
        {
          id: 'group-1',
          name: 'Du lịch Đà Lạt',
          avatarUrl: null,
          status: 'ACTIVE',
          myRole: 'MEMBER',
          joinApproval: 'REQUIRED',
          labels: [],
          myBalance: '350000'
        }
      ]);
    });

    it('myBalance là "0" khi nhóm không có số dư nào của mình (cân bằng)', async () => {
      memberRepo.find.mockResolvedValue([makeMember({ groupId: 'group-1' })]);
      groupRepo.findBy.mockResolvedValue([makeGroup()]);
      balanceChecker.getBalances.mockResolvedValue({ 'member-other': '100' });

      const result = await service.listMyGroups('user-1');

      expect(result[0].myBalance).toBe('0');
    });

    it('chỉ hỏi nhóm thường — nhóm ẩn của tab Sổ nợ không hiện trong danh sách nhóm', async () => {
      memberRepo.find.mockResolvedValue([makeMember({ groupId: 'group-1', role: 'MEMBER' })]);
      groupRepo.findBy.mockResolvedValue([]);

      const result = await service.listMyGroups('user-1');

      expect(groupRepo.findBy).toHaveBeenCalledWith(expect.objectContaining({ kind: 'GROUP' }));
      expect(result).toEqual([]);
    });

    it('returns an empty list without querying groups when the user has no active membership', async () => {
      memberRepo.find.mockResolvedValue([]);

      const result = await service.listMyGroups('user-1');

      expect(result).toEqual([]);
      expect(groupRepo.findBy).not.toHaveBeenCalled();
    });

    it('returns each group member only their own labels, even when both label the same group', async () => {
      const labelA = Object.assign(new GroupLabelEntity(), {
        id: 'label-a',
        ownerId: 'user-1',
        title: 'Nhãn A',
        icon: null,
        color: '#123456',
        createdAt: new Date('2026-01-02T00:00:00.000Z')
      });
      const labelB = Object.assign(new GroupLabelEntity(), {
        ...labelA,
        id: 'label-b',
        ownerId: 'user-2',
        title: 'Nhãn B'
      });
      memberRepo.find.mockResolvedValue([makeMember()]);
      groupRepo.findBy.mockResolvedValue([makeGroup()]);
      labelMapRepo.find.mockResolvedValue([
        { groupId: 'group-1', groupLabelId: 'label-a' } as GroupLabelMapEntity,
        { groupId: 'group-1', groupLabelId: 'label-b' } as GroupLabelMapEntity
      ]);
      labelRepo.find.mockResolvedValueOnce([labelA]).mockResolvedValueOnce([labelB]);

      const resultA = await service.listMyGroups('user-1');
      memberRepo.find.mockResolvedValue([makeMember({ userId: 'user-2' })]);
      const resultB = await service.listMyGroups('user-2');

      expect(labelRepo.find.mock.calls[0]?.[0].where).toMatchObject({ ownerId: 'user-1' });
      expect(labelRepo.find.mock.calls[1]?.[0].where).toMatchObject({ ownerId: 'user-2' });
      expect(resultA[0].labels).toEqual([
        { id: 'label-a', title: 'Nhãn A', icon: null, color: '#123456', createdAt: labelA.createdAt }
      ]);
      expect(resultB[0].labels).toEqual([
        { id: 'label-b', title: 'Nhãn B', icon: null, color: '#123456', createdAt: labelB.createdAt }
      ]);
    });
  });

  describe('getGroupDetail', () => {
    it('throws NotFoundException when the group does not exist', async () => {
      groupRepo.findOne.mockResolvedValue(null);

      await expect(service.getGroupDetail('missing-group', 'MEMBER', 'user-1')).rejects.toThrow(NotFoundException);
    });

    it('orders labels by title, not by the order mapping rows come back in', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.find.mockResolvedValue([makeMember()]);
      labelMapRepo.find.mockResolvedValue([
        { groupId: 'group-1', groupLabelId: 'label-z' } as GroupLabelMapEntity,
        { groupId: 'group-1', groupLabelId: 'label-a' } as GroupLabelMapEntity
      ]);
      // Thứ tự repo trả về (đã ORDER BY title) ngược với thứ tự `mappings`.
      labelRepo.find.mockResolvedValue([
        Object.assign(new GroupLabelEntity(), { id: 'label-a', ownerId: 'user-1', title: 'An' }),
        Object.assign(new GroupLabelEntity(), { id: 'label-z', ownerId: 'user-1', title: 'Zoo' })
      ]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.getGroupDetail('group-1', 'OWNER', 'user-1');

      expect(result.labels.map((label) => label.title)).toEqual(['An', 'Zoo']);
    });

    it('includes only active members, enriched with display name and avatar', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.find.mockResolvedValue([makeMember()]);
      labelMapRepo.find.mockResolvedValue([{ groupId: 'group-1', groupLabelId: 'label-a' } as GroupLabelMapEntity]);
      labelRepo.find.mockResolvedValue([
        Object.assign(new GroupLabelEntity(), {
          id: 'label-a',
          ownerId: 'user-1',
          title: 'Của tôi',
          icon: 'tag',
          color: null,
          createdAt: new Date('2026-01-02T00:00:00.000Z')
        })
      ]);
      usersService.findByIds.mockResolvedValue([
        { id: 'user-1', displayName: 'An', avatarUrl: 'https://example.com/an.png' }
      ]);

      const result = await service.getGroupDetail('group-1', 'OWNER', 'user-1');

      expect(result.labels.map((label) => label.title)).toEqual(['Của tôi']);
      expect(result.members).toEqual([
        {
          id: 'member-1',
          userId: 'user-1',
          displayName: 'An',
          avatarUrl: 'https://example.com/an.png',
          role: 'OWNER',
          joinedAt: makeMember().joinedAt
        }
      ]);
    });

    it('trả kind để mobile nhận ra nhóm ẩn', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ kind: 'HIDDEN', memberKey: 'user-1,user-2' }));
      memberRepo.find.mockResolvedValue([makeMember({ role: 'MEMBER' })]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.getGroupDetail('group-1', 'MEMBER', 'user-1');

      expect(result.kind).toBe('HIDDEN');
    });
  });

  describe('getActiveMembers', () => {
    it('does not return members who have left the group, but their record still exists', async () => {
      memberRepo.find.mockResolvedValue([makeMember()]);

      const result = await service.getActiveMembers('group-1');

      const [findArgs] = memberRepo.find.mock.calls[0] as [{ where: { groupId: string } }];
      expect(findArgs.where.groupId).toBe('group-1');
      expect(result).toEqual([makeMember()]);
    });
  });

  describe('getMembership', () => {
    it('returns null for someone who is not an active member', async () => {
      memberRepo.findOne.mockResolvedValue(null);

      const result = await service.getMembership('group-1', 'stranger');

      expect(result).toBeNull();
    });
  });

  describe('assertGroupWritable', () => {
    it('throws a business exception when the group is archived', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ARCHIVED' }));

      await expect(service.assertGroupWritable('group-1')).rejects.toThrow(BusinessException);
    });

    it('resolves without error when the group is active', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ACTIVE' }));

      await expect(service.assertGroupWritable('group-1')).resolves.toBeUndefined();
    });
  });

  describe('updateGroup', () => {
    it('updates the provided fields and keeps the rest unchanged', async () => {
      const group = makeGroup();
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.updateGroup('group-1', { name: 'Tên mới' });

      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ name: 'Tên mới' }));
      expect(result.name).toBe('Tên mới');
    });

    it('rejects edits when the group is archived', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ARCHIVED' }));

      await expect(service.updateGroup('group-1', { name: 'Tên mới' })).rejects.toThrow(BusinessException);
    });
  });

  describe('updateSettings', () => {
    it('switches join approval to AUTO — applies to both deep link and QR', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      settingsRepo.findOne.mockResolvedValue(makeSettings());

      const result = await service.updateSettings('group-1', { joinApproval: 'AUTO' });

      expect(settingsRepo.save).toHaveBeenCalledWith(expect.objectContaining({ joinApproval: 'AUTO' }));
      expect(result.joinApproval).toBe('AUTO');
    });

    it('rejects edits when the group is archived', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup({ status: 'ARCHIVED' }));

      await expect(service.updateSettings('group-1', { joinApproval: 'AUTO' })).rejects.toThrow(BusinessException);
    });
  });

  describe('addMember', () => {
    it('creates a new membership for a user who is not yet an active member', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      const result = await service.addMember('group-1', 'user-2', 'user-1');

      expect(memberRepo.create).toHaveBeenCalledWith({ groupId: 'group-1', userId: 'user-2', role: 'MEMBER' });
      expect(result).toEqual({
        id: 'member-2',
        userId: 'user-2',
        displayName: 'Bình',
        avatarUrl: null,
        role: 'MEMBER',
        joinedAt: makeMember().joinedAt
      });
      expect(ledgerService.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', actorUserId: 'user-1', action: 'MEMBER_ADDED' })
      );
    });

    it('thông báo GROUP_MEMBER_ADDED cho người được thêm khi người thêm là người khác', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2', 'user-1');

      expect(notificationsService.notifyAfterCommit).toHaveBeenCalledTimes(1);
      const [build] = notificationsService.notifyAfterCommit.mock.calls[0];
      expect(await build()).toEqual([
        {
          type: 'GROUP_MEMBER_ADDED',
          recipientIds: ['user-2'],
          title: 'Bạn được thêm vào nhóm',
          body: 'Bạn vừa được thêm vào nhóm "Du lịch Đà Lạt"',
          data: { type: 'GROUP_MEMBER_ADDED', groupId: 'group-1' }
        }
      ]);
    });

    it('tự vào nhóm (người thêm chính là người được thêm, vd quét QR) → không thông báo cho chính mình', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2', 'user-2');

      expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
    });

    it('creates a fresh membership row for someone who had previously left the group', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      // getMembership chỉ tìm bản ghi active (leftAt IS NULL) — người đã rời không có ở đây.
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-3', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2', 'user-1');

      expect(memberRepo.create).toHaveBeenCalledWith({ groupId: 'group-1', userId: 'user-2', role: 'MEMBER' });
    });

    it('rejects adding a user who is already an active member', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(makeMember());

      await expect(service.addMember('group-1', 'user-1', 'user-1')).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
      expect(ledgerService.appendAfterCommit).not.toHaveBeenCalled();
    });

    it('rejects adding a user id that does not exist', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([]);

      await expect(service.addMember('group-1', 'ghost', 'user-1')).rejects.toThrow(NotFoundException);
    });
  });

  describe('removeMember', () => {
    it('rejects removing a member whose balance is not zero', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));
      balanceChecker.assertMemberZero.mockRejectedValue(new BusinessException('MEMBER_HAS_BALANCE', 'còn nợ'));

      await expect(service.removeMember('group-1', 'member-2', 'member-1', 'user-1')).rejects.toThrow(
        BusinessException
      );
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('marks the member as left once the balance check passes', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      const member = makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' });
      memberRepo.findOne.mockResolvedValue(member);
      balanceChecker.assertMemberZero.mockResolvedValue(undefined);
      memberRepo.save.mockResolvedValue(member);

      await service.removeMember('group-1', 'member-2', 'member-1', 'user-1');

      expect(balanceChecker.assertMemberZero).toHaveBeenCalledWith('group-1', 'member-2');
      const [savedMember] = memberRepo.save.mock.calls[0] as [GroupMemberEntity];
      expect(savedMember.leftAt).toBeInstanceOf(Date);
      expect(ledgerService.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', actorUserId: 'user-1', action: 'MEMBER_REMOVED' })
      );
    });

    it('blocks an OWNER from removing themselves', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(makeMember());

      await expect(service.removeMember('group-1', 'member-1', 'member-1', 'user-1')).rejects.toThrow(
        BusinessException
      );
      expect(balanceChecker.assertMemberZero).not.toHaveBeenCalled();
    });

    it('throws NotFoundException when the member is not an active member of this group', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      memberRepo.findOne.mockResolvedValue(null);

      await expect(service.removeMember('group-1', 'unknown-member', 'member-1', 'user-1')).rejects.toThrow(
        NotFoundException
      );
    });
  });

  describe('archiveGroup', () => {
    it('rejects archiving when any balance is not zero', async () => {
      balanceChecker.assertAllZero.mockRejectedValue(new BusinessException('GROUP_HAS_BALANCE', 'còn nợ'));

      await expect(service.archiveGroup('group-1', 'user-1')).rejects.toThrow(BusinessException);
      expect(groupRepo.save).not.toHaveBeenCalled();
    });

    it('sets the group to ARCHIVED once every balance is zero', async () => {
      balanceChecker.assertAllZero.mockResolvedValue(undefined);
      const group = makeGroup();
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.archiveGroup('group-1', 'user-1');

      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ARCHIVED' }));
      expect(result.status).toBe('ARCHIVED');
      expect(ledgerService.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', actorUserId: 'user-1', action: 'GROUP_ARCHIVED' })
      );
    });
  });

  describe('unarchiveGroup', () => {
    it('sets an archived group back to ACTIVE without checking balances', async () => {
      const group = makeGroup({ status: 'ARCHIVED' });
      groupRepo.findOne.mockResolvedValue(group);
      groupRepo.save.mockImplementation((g) => Promise.resolve(g as GroupEntity));
      memberRepo.find.mockResolvedValue([makeMember()]);
      usersService.findByIds.mockResolvedValue([{ id: 'user-1', displayName: 'An', avatarUrl: null }]);

      const result = await service.unarchiveGroup('group-1', 'user-1');

      expect(balanceChecker.assertAllZero).not.toHaveBeenCalled();
      expect(groupRepo.save).toHaveBeenCalledWith(expect.objectContaining({ status: 'ACTIVE' }));
      expect(result.status).toBe('ACTIVE');
      expect(ledgerService.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', actorUserId: 'user-1', action: 'GROUP_UNARCHIVED' })
      );
    });
  });
});
