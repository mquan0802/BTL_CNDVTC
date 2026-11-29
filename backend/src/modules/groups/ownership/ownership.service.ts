import { HttpStatus, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { LedgerTargetType } from '../../ledger/constants/ledger-target-type.constant';
import { LedgerEntryType } from '../../ledger/enums/ledger-entry-type.enum';
import { LedgerService } from '../../ledger/ledger.service';
import { GroupErrorCode } from '../constants/group-error-code.constant';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { BALANCE_CHECKER, BalanceChecker } from '../interfaces/balance-checker.interface';
import type { GroupDetail } from '../interfaces';
import { OwnershipErrorCode } from './constants/ownership-error-code.constant';

@Injectable()
export class OwnershipService {
  constructor(
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly groupsService: GroupsService,
    private readonly ledgerService: LedgerService,
    @Inject(BALANCE_CHECKER) private readonly balanceChecker: BalanceChecker
  ) {}

  @Transactional()
  async transferOwnership(groupId: string, currentOwner: GroupMemberEntity, toMemberId: string): Promise<GroupDetail> {
    if (toMemberId === currentOwner.id) {
      throw new BusinessException(
        OwnershipErrorCode.CANNOT_TRANSFER_TO_SELF,
        'Không thể chuyển quyền chủ nhóm cho chính mình'
      );
    }

    const toMember = await this.memberRepo.findOne({ where: { id: toMemberId, groupId, leftAt: IsNull() } });
    if (!toMember) {
      throw new NotFoundException('Không tìm thấy thành viên đang hoạt động này trong nhóm');
    }

    currentOwner.role = GroupMemberRole.MEMBER;
    toMember.role = GroupMemberRole.OWNER;
    await this.memberRepo.save([currentOwner, toMember]);

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId: currentOwner.userId,
      action: LedgerEntryType.OWNERSHIP_TRANSFERRED,
      targetType: LedgerTargetType.GROUP,
      targetId: groupId,
      beforeData: { ownerMemberId: currentOwner.id, ownerUserId: currentOwner.userId },
      afterData: { ownerMemberId: toMember.id, ownerUserId: toMember.userId }
    });

    return this.groupsService.getGroupDetail(groupId, GroupMemberRole.MEMBER, currentOwner.userId);
  }

  @Transactional()
  async leaveGroup(groupId: string, membership: GroupMemberEntity): Promise<void> {
    // Tập thành viên của nhóm ẩn là khoá `member_key` — rời nhóm sẽ làm khoá nói sai sự thật.
    const group = await this.groupsService.findGroupOrThrow(groupId);
    if (group.kind === 'HIDDEN') {
      throw new BusinessException(GroupErrorCode.GROUP_HIDDEN, 'Không thể rời sổ nợ riêng', HttpStatus.CONFLICT);
    }

    await this.balanceChecker.assertMemberZero(groupId, membership.id);

    if (membership.role === GroupMemberRole.OWNER) {
      const activeCount = await this.memberRepo.count({ where: { groupId, leftAt: IsNull() } });
      if (activeCount > 1) {
        throw new BusinessException(
          OwnershipErrorCode.OWNER_MUST_TRANSFER_BEFORE_LEAVING,
          'Chủ nhóm phải chuyển quyền cho thành viên khác trước khi rời nhóm'
        );
      }
      await this.groupsService.archiveGroup(groupId, membership.userId);
    }

    membership.leftAt = new Date();
    await this.memberRepo.save(membership);

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId: membership.userId,
      action: LedgerEntryType.MEMBER_REMOVED,
      targetType: LedgerTargetType.GROUP_MEMBER,
      targetId: membership.id,
      beforeData: { leftAt: null },
      afterData: { leftAt: membership.leftAt, userId: membership.userId }
    });
  }
}
