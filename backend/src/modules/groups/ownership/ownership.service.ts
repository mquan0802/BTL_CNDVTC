import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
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

    currentOwner.role = 'MEMBER';
    toMember.role = 'OWNER';
    await this.memberRepo.save([currentOwner, toMember]);

    return this.groupsService.getGroupDetail(groupId, 'MEMBER');
  }

  async leaveGroup(groupId: string, membership: GroupMemberEntity): Promise<void> {
    await this.balanceChecker.assertMemberZero(groupId, membership.id);

    if (membership.role === 'OWNER') {
      const activeCount = await this.memberRepo.count({ where: { groupId, leftAt: IsNull() } });
      if (activeCount > 1) {
        throw new BusinessException(
          OwnershipErrorCode.OWNER_MUST_TRANSFER_BEFORE_LEAVING,
          'Chủ nhóm phải chuyển quyền cho thành viên khác trước khi rời nhóm'
        );
      }
      await this.groupsService.archiveGroup(groupId);
    }

    membership.leftAt = new Date();
    await this.memberRepo.save(membership);
  }
}
