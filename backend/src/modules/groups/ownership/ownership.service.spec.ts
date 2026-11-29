import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { BalanceChecker } from '../interfaces/balance-checker.interface';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { LedgerEntryType } from '../../ledger/enums/ledger-entry-type.enum';
import { LedgerService } from '../../ledger/ledger.service';
import { OwnershipService } from './ownership.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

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

describe('OwnershipService', () => {
  let service: OwnershipService;
  let memberRepo: jest.Mocked<Pick<Repository<GroupMemberEntity>, 'findOne' | 'save' | 'count'>>;
  let groupsService: jest.Mocked<Pick<GroupsService, 'getGroupDetail' | 'archiveGroup' | 'findGroupOrThrow'>>;
  let ledgerService: jest.Mocked<Pick<LedgerService, 'appendAfterCommit'>>;
  let balanceChecker: jest.Mocked<BalanceChecker>;

  beforeEach(() => {
    memberRepo = { findOne: jest.fn(), save: jest.fn(), count: jest.fn() };
    groupsService = {
      getGroupDetail: jest.fn(),
      archiveGroup: jest.fn(),
      findGroupOrThrow: jest.fn().mockResolvedValue({ id: 'group-1', kind: 'GROUP' })
    };
    ledgerService = { appendAfterCommit: jest.fn() };
    balanceChecker = {
      assertAllZero: jest.fn(),
      assertMemberZero: jest.fn(),
      getBalances: jest.fn().mockResolvedValue({})
    };

    service = new OwnershipService(
      memberRepo as unknown as Repository<GroupMemberEntity>,
      groupsService as unknown as GroupsService,
      ledgerService as unknown as LedgerService,
      balanceChecker
    );
  });

  describe('transferOwnership', () => {
    it('rejects transferring ownership to yourself', async () => {
      const owner = makeMember();

      await expect(service.transferOwnership('group-1', owner, owner.id)).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('throws NotFoundException when the target is not an active member of this group', async () => {
      memberRepo.findOne.mockResolvedValue(null);

      await expect(service.transferOwnership('group-1', makeMember(), 'left-member')).rejects.toThrow(
        NotFoundException
      );
    });

    it('swaps roles and returns the updated group detail', async () => {
      const owner = makeMember();
      const target = makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' });
      memberRepo.findOne.mockResolvedValue(target);
      groupsService.getGroupDetail.mockResolvedValue({
        id: 'group-1',
        name: 'Du lịch Đà Lạt',
        avatarUrl: null,
        status: 'ACTIVE',
        myRole: 'MEMBER',
        joinApproval: 'REQUIRED',
        kind: 'GROUP',
        members: [],
        labels: []
      });

      await service.transferOwnership('group-1', owner, target.id);

      expect(owner.role).toBe('MEMBER');
      expect(target.role).toBe('OWNER');
      expect(memberRepo.save).toHaveBeenCalledWith([owner, target]);
      expect(ledgerService.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          groupId: 'group-1',
          actorUserId: owner.userId,
          action: LedgerEntryType.OWNERSHIP_TRANSFERRED,
          targetType: 'group',
          targetId: 'group-1'
        })
      );
    });
  });

  describe('leaveGroup', () => {
    it('từ chối rời nhóm ẩn: rời sẽ phá khoá member_key của sổ nợ', async () => {
      groupsService.findGroupOrThrow.mockResolvedValue({ id: 'group-1', kind: 'HIDDEN' } as never);

      await expect(service.leaveGroup('group-1', makeMember({ role: 'MEMBER' }))).rejects.toMatchObject({
        errorCode: 'GROUP_HIDDEN'
      });
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('rejects leaving when the balance is not zero', async () => {
      balanceChecker.assertMemberZero.mockRejectedValue(new BusinessException('MEMBER_HAS_BALANCE', 'còn nợ'));

      await expect(service.leaveGroup('group-1', makeMember({ role: 'MEMBER' }))).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('lets a regular member leave once the balance check passes', async () => {
      const member = makeMember({ role: 'MEMBER' });
      balanceChecker.assertMemberZero.mockResolvedValue(undefined);
      memberRepo.save.mockResolvedValue(member);

      await service.leaveGroup('group-1', member);

      expect(member.leftAt).toBeInstanceOf(Date);
      expect(groupsService.archiveGroup).not.toHaveBeenCalled();
    });

    it('rejects an OWNER leaving while other active members remain', async () => {
      balanceChecker.assertMemberZero.mockResolvedValue(undefined);
      memberRepo.count.mockResolvedValue(2);

      await expect(service.leaveGroup('group-1', makeMember())).rejects.toThrow(BusinessException);
      expect(memberRepo.save).not.toHaveBeenCalled();
    });

    it('archives the group when the sole remaining OWNER leaves', async () => {
      const owner = makeMember();
      balanceChecker.assertMemberZero.mockResolvedValue(undefined);
      memberRepo.count.mockResolvedValue(1);
      memberRepo.save.mockResolvedValue(owner);

      await service.leaveGroup('group-1', owner);

      expect(groupsService.archiveGroup).toHaveBeenCalledWith('group-1', owner.userId);
      expect(owner.leftAt).toBeInstanceOf(Date);
    });
  });
});
