import { BadRequestException, ForbiddenException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BalancesService } from 'src/modules/balances/balances.service';
import { FriendDebtGroupRow } from 'src/modules/balances/friend-debts';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { GroupMemberRole } from 'src/modules/groups/constants/group-member-role.constant';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupSettingsEntity } from 'src/modules/groups/entities/group-settings.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { UsersService } from 'src/modules/users/users.service';
import { FriendDebtResponseDto } from './dto/hidden-groups.dto';
import { hiddenGroupName, hiddenMemberKey } from './hidden-groups.logic';

/** Nhóm ẩn của tab "Sổ nợ" (spec 2026-11-18-nhom-an-no-ca-nhan-design.md). */
@Injectable()
export class HiddenGroupsService {
  constructor(
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(GroupSettingsEntity) private readonly settingsRepo: Repository<GroupSettingsEntity>,
    private readonly friendships: FriendshipsService,
    private readonly balances: BalancesService,
    private readonly users: UsersService
  ) {}

  /**
   * Tìm hoặc tạo nhóm ẩn cho {người gọi} ∪ memberUserIds. Idempotent: cùng tập người (thứ tự nào cũng được)
   * trả cùng một nhóm; hai request song song đụng `UQ_groups_hidden_member_key` thì bên thua đọc lại nhóm
   * của bên thắng. Mọi thành viên là MEMBER — không ai là chủ nhóm, nên route quản trị tự từ chối.
   */
  @Transactional()
  async openHiddenGroup(userId: string, memberUserIds: string[]): Promise<{ groupId: string }> {
    if (memberUserIds.includes(userId)) {
      throw new BadRequestException('Không cần chọn chính mình');
    }
    for (const other of memberUserIds) {
      if (!(await this.friendships.areFriends(userId, other))) {
        throw new ForbiddenException('Chỉ ghi nợ được với bạn bè');
      }
    }

    const memberKey = hiddenMemberKey([userId, ...memberUserIds]);
    const existing = await this.groupRepo.findOne({ where: { kind: 'HIDDEN', memberKey } });
    if (existing) return { groupId: existing.id };

    const allUserIds = memberKey.split(',');
    const names = new Map((await this.users.findByIds(allUserIds)).map((u) => [u.id, u.displayName]));
    const inserted = await this.groupRepo
      .createQueryBuilder()
      .insert()
      .values({
        name: hiddenGroupName(allUserIds.map((id) => names.get(id) ?? 'Thành viên')),
        createdBy: userId,
        kind: 'HIDDEN',
        memberKey
      })
      .orIgnore()
      .returning('id')
      .execute();
    const groupId = (inserted.raw as { id: string }[])[0]?.id;
    if (!groupId) {
      const winner = await this.groupRepo.findOneOrFail({ where: { kind: 'HIDDEN', memberKey } });
      return { groupId: winner.id };
    }

    await this.memberRepo.insert(allUserIds.map((id) => ({ groupId, userId: id, role: GroupMemberRole.MEMBER })));
    await this.settingsRepo.insert({ groupId });
    return { groupId };
  }

  /** Số nợ ròng với từng người bạn qua các nhóm ẩn mình đang ở — `BalancesService.computeFriendDebts`. */
  async listDebts(userId: string): Promise<FriendDebtResponseDto[]> {
    const groups = await this.memberRepo.query<FriendDebtGroupRow[]>(
      `SELECT gm.group_id AS "groupId", g.name AS "groupName", gm.id AS "myMemberId"
         FROM group_members gm
         JOIN groups g ON g.id = gm.group_id
        WHERE gm.user_id = $1 AND gm.left_at IS NULL AND g.kind = 'HIDDEN'`,
      [userId]
    );
    const totals = await this.balances.computeFriendDebts(userId, groups);
    const profiles = new Map((await this.users.findByIds(totals.map((t) => t.friendId))).map((u) => [u.id, u]));
    return totals.map((t) => ({
      ...t,
      displayName: profiles.get(t.friendId)?.displayName ?? 'Thành viên',
      avatarUrl: profiles.get(t.friendId)?.avatarUrl ?? null
    }));
  }
}
