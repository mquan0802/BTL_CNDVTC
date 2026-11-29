import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { LedgerTargetType } from '../ledger/constants/ledger-target-type.constant';
import { LedgerEntryType } from '../ledger/enums/ledger-entry-type.enum';
import { LedgerService } from '../ledger/ledger.service';
import { NotificationsService } from '../notifications/notifications.service';
import { UsersService } from '../users/users.service';
import { GroupErrorCode } from './constants/group-error-code.constant';
import { GroupMemberRole } from './constants/group-member-role.constant';
import { CreateGroupDto } from './dto/create-group.dto';
import { UpdateGroupDto } from './dto/update-group.dto';
import { UpdateGroupSettingsDto } from './dto/update-group-settings.dto';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { GroupSettingsEntity } from './entities/group-settings.entity';
import { GroupEntity } from './entities/group.entity';
import { BALANCE_CHECKER, BalanceChecker } from './interfaces/balance-checker.interface';
import type { GroupDetail, GroupLabelSummary, GroupMemberSummary, GroupSummary, MyGroupSummary } from './interfaces';

@Injectable()
export class GroupsService {
  constructor(
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    @InjectRepository(GroupSettingsEntity) private readonly settingsRepo: Repository<GroupSettingsEntity>,
    @InjectRepository(GroupLabelEntity) private readonly labelRepo: Repository<GroupLabelEntity>,
    @InjectRepository(GroupLabelMapEntity) private readonly labelMapRepo: Repository<GroupLabelMapEntity>,
    private readonly usersService: UsersService,
    private readonly ledgerService: LedgerService,
    @Inject(BALANCE_CHECKER) private readonly balanceChecker: BalanceChecker,
    private readonly notificationsService: NotificationsService
  ) {}

  @Transactional()
  async createGroup(ownerId: string, dto: CreateGroupDto): Promise<GroupDetail> {
    const group = await this.groupRepo.save(
      this.groupRepo.create({ name: dto.name, avatarUrl: dto.avatarUrl ?? null, createdBy: ownerId })
    );
    await this.memberRepo.save(
      this.memberRepo.create({ groupId: group.id, userId: ownerId, role: GroupMemberRole.OWNER })
    );
    await this.settingsRepo.save(this.settingsRepo.create({ groupId: group.id }));

    return this.getGroupDetail(group.id, GroupMemberRole.OWNER, ownerId);
  }

  async listMyGroups(userId: string): Promise<MyGroupSummary[]> {
    const memberships = await this.memberRepo.find({ where: { userId, leftAt: IsNull() } });
    if (memberships.length === 0) {
      return [];
    }

    // Về lý thuyết mỗi người chỉ có 1 bản ghi thành viên đang hoạt động/nhóm
    // (addMember/join-request đều kiểm tra trước khi thêm), nhưng dữ liệu cũ
    // hoặc race-condition hiếm gặp vẫn có thể để lại 2 bản ghi trỏ cùng 1
    // nhóm — nếu lọt xuống client, 2 `GroupSummary` cùng `id` làm crash mọi
    // dropdown chọn nhóm (Flutter không chấp nhận dropdown có 2 item trùng
    // value). Dedupe ngay tại đây vì mọi nơi liệt kê nhóm của 1 người đều đi
    // qua hàm này.
    const membershipByGroupId = new Map(memberships.map((m) => [m.groupId, m]));
    const groupIds = [...membershipByGroupId.keys()];
    // Nhóm ẩn (tab "Sổ nợ") có màn riêng; vòng dưới bỏ qua nhóm không có trong `groupsById`.
    const groups = await this.groupRepo.findBy({ id: In(groupIds), kind: 'GROUP' });
    const groupsById = new Map(groups.map((g) => [g.id, g]));
    const settingsByGroupId = await this.getSettingsMap(groupIds);
    const labelsByGroupId = await this.getLabelsMap(groupIds, userId);

    const rows = await Promise.all(
      groupIds.map(async (groupId): Promise<MyGroupSummary | null> => {
        const group = groupsById.get(groupId);
        const settings = settingsByGroupId.get(groupId);
        const membership = membershipByGroupId.get(groupId);
        if (!group || !settings) return null;
        const balances = await this.balanceChecker.getBalances(groupId);
        return {
          ...this.toSummary(group, membership.role, settings),
          labels: labelsByGroupId.get(groupId) ?? [],
          myBalance: balances[membership.id] ?? '0'
        };
      })
    );
    return rows.filter((row): row is MyGroupSummary => row !== null);
  }

  async getGroupDetail(groupId: string, myRole: GroupMemberRole, userId: string): Promise<GroupDetail> {
    const group = await this.findGroupOrThrow(groupId);
    const settings = await this.findSettingsOrThrow(groupId);
    const activeMembers = await this.getActiveMembers(groupId);
    const users = await this.usersService.findByIds(activeMembers.map((m) => m.userId));
    const usersById = new Map(users.map((u) => [u.id, u]));

    const members: GroupMemberSummary[] = activeMembers.map((member) => {
      const user = usersById.get(member.userId);
      return {
        id: member.id,
        userId: member.userId,
        displayName: user?.displayName ?? '',
        avatarUrl: user?.avatarUrl ?? null,
        role: member.role,
        joinedAt: member.joinedAt
      };
    });

    const labels = (await this.getLabelsMap([groupId], userId)).get(groupId) ?? [];
    return { ...this.toSummary(group, myRole, settings), kind: group.kind, labels, members };
  }

  /** Dùng bởi module khác (ví dụ luồng chấp nhận lời mời) để biết nhóm có cần duyệt hay không. */
  async getSettings(groupId: string): Promise<GroupSettingsEntity | null> {
    return this.settingsRepo.findOne({ where: { groupId } });
  }

  async updateSettings(groupId: string, dto: UpdateGroupSettingsDto): Promise<GroupSettingsEntity> {
    await this.assertGroupWritable(groupId);
    const settings = await this.findSettingsOrThrow(groupId);

    if (dto.joinApproval !== undefined) {
      settings.joinApproval = dto.joinApproval;
    }

    return this.settingsRepo.save(settings);
  }

  /** Dùng bởi module khác để nạp danh sách thành viên đang hoạt động. */
  async getActiveMembers(groupId: string): Promise<GroupMemberEntity[]> {
    return this.memberRepo.find({ where: { groupId, leftAt: IsNull() }, order: { joinedAt: 'ASC' } });
  }

  /** Dùng bởi module khác để kiểm quyền: null nếu không phải thành viên đang hoạt động. */
  async getMembership(groupId: string, userId: string): Promise<GroupMemberEntity | null> {
    return this.memberRepo.findOne({ where: { groupId, userId, leftAt: IsNull() } });
  }

  /** Dùng bởi module khác: ném lỗi nếu nhóm đã lưu trữ (chỉ-đọc). */
  async assertGroupWritable(groupId: string): Promise<void> {
    const group = await this.findGroupOrThrow(groupId);
    if (group.status === 'ARCHIVED') {
      throw new BusinessException(GroupErrorCode.GROUP_ARCHIVED, 'Nhóm đã lưu trữ, không thể chỉnh sửa');
    }
  }

  async updateGroup(groupId: string, dto: UpdateGroupDto, userId?: string): Promise<GroupDetail> {
    await this.assertGroupWritable(groupId);
    const group = await this.findGroupOrThrow(groupId);

    if (dto.name !== undefined) {
      group.name = dto.name;
    }
    if (dto.avatarUrl !== undefined) {
      group.avatarUrl = dto.avatarUrl;
    }
    await this.groupRepo.save(group);

    return this.getGroupDetail(groupId, GroupMemberRole.OWNER, userId);
  }

  /** `actorUserId`: người thực hiện thao tác thêm — trưởng nhóm thêm trực tiếp, hoặc chính
   * người tự vào (QR/duyệt yêu cầu truyền `userId` làm actor). Ghi rõ vì entity chỉ mang
   * danh tính người *được* thêm, không mang danh tính người gọi API (Mục 7.2, ledger). */
  @Transactional()
  async addMember(groupId: string, userId: string, actorUserId: string): Promise<GroupMemberSummary> {
    await this.assertGroupWritable(groupId);

    const [user] = await this.usersService.findByIds([userId]);
    if (!user) {
      throw new NotFoundException('Không tìm thấy người dùng');
    }

    const existing = await this.getMembership(groupId, userId);
    if (existing) {
      throw new BusinessException(GroupErrorCode.ALREADY_MEMBER, 'Người này đã là thành viên của nhóm');
    }

    const member = await this.memberRepo.save(
      this.memberRepo.create({ groupId, userId, role: GroupMemberRole.MEMBER })
    );

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId,
      action: LedgerEntryType.MEMBER_ADDED,
      targetType: LedgerTargetType.GROUP_MEMBER,
      targetId: member.id,
      afterData: { memberId: member.id, userId: member.userId }
    });

    // `addMember` là cửa duy nhất để vào nhóm (lời mời cũng gọi qua đây). Tự vào thì không báo cho chính mình.
    if (userId !== actorUserId) {
      this.notificationsService.notifyAfterCommit(async () => {
        const group = await this.findGroupOrThrow(groupId);
        return [
          {
            type: 'GROUP_MEMBER_ADDED',
            recipientIds: [userId],
            title: 'Bạn được thêm vào nhóm',
            body: `Bạn vừa được thêm vào nhóm "${group.name}"`,
            data: { type: 'GROUP_MEMBER_ADDED', groupId }
          }
        ];
      });
    }

    return {
      id: member.id,
      userId: member.userId,
      displayName: user.displayName,
      avatarUrl: user.avatarUrl,
      role: member.role,
      joinedAt: member.joinedAt
    };
  }

  /** `actorUserId`: người thực hiện thao tác xóa (trưởng nhóm) — xem ghi chú ở `addMember`. */
  @Transactional()
  async removeMember(
    groupId: string,
    memberId: string,
    requesterMembershipId: string,
    actorUserId: string
  ): Promise<void> {
    await this.assertGroupWritable(groupId);

    const member = await this.memberRepo.findOne({ where: { id: memberId, groupId, leftAt: IsNull() } });
    if (!member) {
      throw new NotFoundException('Không tìm thấy thành viên đang hoạt động này trong nhóm');
    }
    if (member.id === requesterMembershipId) {
      throw new BusinessException(
        GroupErrorCode.OWNER_CANNOT_REMOVE_SELF,
        'Chủ nhóm không thể tự xóa mình khỏi nhóm — hãy chuyển quyền chủ nhóm trước'
      );
    }

    await this.balanceChecker.assertMemberZero(groupId, memberId);

    member.leftAt = new Date();
    await this.memberRepo.save(member);

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId,
      action: LedgerEntryType.MEMBER_REMOVED,
      targetType: LedgerTargetType.GROUP_MEMBER,
      targetId: member.id,
      beforeData: { leftAt: null },
      afterData: { leftAt: member.leftAt, userId: member.userId }
    });
  }

  /** `actorUserId`: người thực hiện thao tác lưu trữ — trưởng nhóm, hoặc chủ nhóm vừa rời
   * (khi `leaveGroup` tự động archive) — xem ghi chú ở `addMember`. */
  @Transactional()
  async archiveGroup(groupId: string, actorUserId: string): Promise<GroupDetail> {
    await this.balanceChecker.assertAllZero(groupId);

    const group = await this.findGroupOrThrow(groupId);
    group.status = 'ARCHIVED';
    await this.groupRepo.save(group);

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId,
      action: LedgerEntryType.GROUP_ARCHIVED,
      targetType: LedgerTargetType.GROUP,
      targetId: groupId,
      beforeData: { status: 'ACTIVE' },
      afterData: { status: 'ARCHIVED' }
    });

    return this.getGroupDetail(groupId, GroupMemberRole.OWNER, actorUserId);
  }

  /** `actorUserId`: người thực hiện thao tác bỏ lưu trữ — xem ghi chú ở `addMember`. */
  @Transactional()
  async unarchiveGroup(groupId: string, actorUserId: string): Promise<GroupDetail> {
    const group = await this.findGroupOrThrow(groupId);
    group.status = 'ACTIVE';
    await this.groupRepo.save(group);

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId,
      action: LedgerEntryType.GROUP_UNARCHIVED,
      targetType: LedgerTargetType.GROUP,
      targetId: groupId,
      beforeData: { status: 'ARCHIVED' },
      afterData: { status: 'ACTIVE' }
    });

    return this.getGroupDetail(groupId, GroupMemberRole.OWNER, actorUserId);
  }

  async findGroupOrThrow(groupId: string): Promise<GroupEntity> {
    const group = await this.groupRepo.findOne({ where: { id: groupId } });
    if (!group) {
      throw new NotFoundException('Không tìm thấy nhóm');
    }
    return group;
  }

  /** Luôn tồn tại song song với group (tạo cùng lúc trong createGroup) — thiếu là lỗi dữ liệu. */
  private async findSettingsOrThrow(groupId: string): Promise<GroupSettingsEntity> {
    const settings = await this.settingsRepo.findOne({ where: { groupId } });
    if (!settings) {
      throw new NotFoundException('Không tìm thấy cấu hình nhóm');
    }
    return settings;
  }

  private async getSettingsMap(groupIds: string[]): Promise<Map<string, GroupSettingsEntity>> {
    const settings = await this.settingsRepo.findBy({ groupId: In(groupIds) });
    return new Map(settings.map((s) => [s.groupId, s]));
  }

  private async getLabelsMap(groupIds: string[], userId: string): Promise<Map<string, GroupLabelSummary[]>> {
    if (groupIds.length === 0) return new Map();

    const mappings = await this.labelMapRepo.find({ where: { groupId: In(groupIds) } });
    const labelIds = [...new Set(mappings.map((mapping) => mapping.groupLabelId))];
    if (labelIds.length === 0) return new Map();

    const labels = await this.labelRepo.find({
      where: { id: In(labelIds), ownerId: userId },
      order: { title: 'ASC' }
    });
    const groupIdsByLabel = new Map<string, string[]>();
    for (const mapping of mappings) {
      const ids = groupIdsByLabel.get(mapping.groupLabelId) ?? [];
      ids.push(mapping.groupId);
      groupIdsByLabel.set(mapping.groupLabelId, ids);
    }

    // Lặp theo `labels` (đã sắp theo title) để mỗi nhóm nhận nhãn đúng thứ tự, không phụ thuộc thứ tự `mappings`.
    const result = new Map<string, GroupLabelSummary[]>();
    for (const label of labels) {
      for (const groupId of groupIdsByLabel.get(label.id) ?? []) {
        const groupLabels = result.get(groupId) ?? [];
        groupLabels.push(this.toLabelSummary(label));
        result.set(groupId, groupLabels);
      }
    }

    return result;
  }

  private toLabelSummary(label: GroupLabelEntity): GroupLabelSummary {
    return {
      id: label.id,
      title: label.title,
      icon: label.icon,
      color: label.color,
      createdAt: label.createdAt
    };
  }

  private toSummary(group: GroupEntity, myRole: GroupMemberRole, settings: GroupSettingsEntity): GroupSummary {
    return {
      id: group.id,
      name: group.name,
      avatarUrl: group.avatarUrl,
      status: group.status,
      myRole,
      joinApproval: settings.joinApproval,
      labels: []
    };
  }
}
