import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { randomBytes } from 'crypto';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from '../../../common/exceptions/business.exception';
import { appLinkUrl } from '../../app-links/app-links.controller';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupEntity } from '../entities/group.entity';
import { GroupsService } from '../groups.service';
import { InviteErrorCode } from './constants/invite-error-code.constant';
import { GroupInviteEntity } from './entities/group-invite.entity';
import type {
  AcceptInviteResult,
  InviteLinkView,
  InvitePreview,
  QrInviteStatus,
  QrInviteView
} from './interfaces/invite.interface';
import { JoinRequestsService } from './join-requests.service';

/** Link https qua trang trung gian `/l/invite/:token` — xem contracts/README.md. */
export const INVITE_DEEP_LINK_PREFIX = appLinkUrl('invite', '');
export const QR_MAX_LIFETIME_MS = 30 * 24 * 60 * 60 * 1000;

@Injectable()
export class GroupInvitesService {
  constructor(
    @InjectRepository(GroupInviteEntity) private readonly inviteRepo: Repository<GroupInviteEntity>,
    @InjectRepository(GroupEntity) private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity) private readonly memberRepo: Repository<GroupMemberEntity>,
    private readonly groupsService: GroupsService,
    private readonly joinRequestsService: JoinRequestsService
  ) {}

  async getOrCreateLink(groupId: string, userId: string): Promise<InviteLinkView> {
    const active = await this.inviteRepo.findOne({ where: { groupId, type: 'LINK', revokedAt: IsNull() } });
    return this.toLinkView(active ?? (await this.createLink(groupId, userId)));
  }

  @Transactional()
  async rotateLink(groupId: string, userId: string, expiresAt?: Date): Promise<InviteLinkView> {
    if (expiresAt && expiresAt.getTime() <= Date.now()) {
      throw new BusinessException(InviteErrorCode.LINK_EXPIRY_INVALID, 'Hạn dùng deep link phải ở tương lai');
    }
    await this.inviteRepo.update({ groupId, type: 'LINK', revokedAt: IsNull() }, { revokedAt: new Date() });
    return this.toLinkView(await this.createLink(groupId, userId, expiresAt ?? null));
  }

  async createQr(groupId: string, userId: string, expiresAt: Date): Promise<QrInviteView> {
    const remainingMs = expiresAt.getTime() - Date.now();
    if (remainingMs <= 0 || remainingMs > QR_MAX_LIFETIME_MS) {
      throw new BusinessException(
        InviteErrorCode.QR_EXPIRY_INVALID,
        'Hạn dùng mã QR phải ở tương lai và không quá 30 ngày'
      );
    }

    const invite = await this.inviteRepo.save(
      this.inviteRepo.create({ groupId, type: 'QR', token: this.newToken(), expiresAt, createdBy: userId })
    );
    return this.toQrView(invite);
  }

  async listQrs(groupId: string): Promise<QrInviteView[]> {
    const invites = await this.inviteRepo.find({ where: { groupId, type: 'QR' }, order: { createdAt: 'DESC' } });
    return invites.map((invite) => this.toQrView(invite));
  }

  async revokeQr(groupId: string, inviteId: string): Promise<void> {
    const invite = await this.inviteRepo.findOne({ where: { id: inviteId, groupId, type: 'QR' } });
    if (!invite) {
      throw new NotFoundException('Không tìm thấy mã QR mời');
    }
    if (!invite.revokedAt) {
      invite.revokedAt = new Date();
      await this.inviteRepo.save(invite);
    }
  }

  /** Công khai — không trả groupId hay danh sách thành viên (Mục 7.2). */
  async preview(token: string): Promise<InvitePreview> {
    const invite = await this.findValidInvite(token);
    const group = await this.groupRepo.findOne({ where: { id: invite.groupId } });
    if (!group) {
      throw this.invalidInvite();
    }
    const memberCount = await this.memberRepo.count({ where: { groupId: group.id, leftAt: IsNull() } });

    return {
      type: invite.type,
      group: { name: group.name, avatarUrl: group.avatarUrl, memberCount },
      expiresAt: invite.expiresAt
    };
  }

  @Transactional()
  async accept(token: string, userId: string): Promise<AcceptInviteResult> {
    const invite = await this.findValidInvite(token);
    const settings = await this.groupsService.getSettings(invite.groupId);

    // Hành vi vào nhóm phụ thuộc cấu hình của nhóm (joinApproval), không
    // còn phụ thuộc loại lời mời (deep link hay QR) như trước.
    if (settings?.joinApproval !== 'AUTO') {
      const request = await this.joinRequestsService.create(invite.groupId, userId);
      return { status: 'PENDING', requestId: request.id };
    }

    // addMember đã chặn nhóm lưu trữ và trùng thành viên.
    // Tự vào bằng QR — actor chính là người vào, không có ai khác thực hiện thay.
    await this.groupsService.addMember(invite.groupId, userId, userId);
    await this.joinRequestsService.markApprovedOnDirectJoin(invite.groupId, userId);
    return { status: 'JOINED', groupId: invite.groupId };
  }

  private async findValidInvite(token: string): Promise<GroupInviteEntity> {
    const invite = await this.inviteRepo.findOne({ where: { token } });
    const expired = !!invite?.expiresAt && invite.expiresAt.getTime() <= Date.now();
    if (!invite || invite.revokedAt || expired) {
      throw this.invalidInvite();
    }
    return invite;
  }

  /** Cùng một lỗi cho sai / hết hạn / đã thu hồi — không cho người ngoài dò token nào từng tồn tại. */
  private invalidInvite(): BusinessException {
    return new BusinessException(InviteErrorCode.INVITE_INVALID, 'Lời mời không còn hiệu lực', HttpStatus.NOT_FOUND);
  }

  private createLink(groupId: string, userId: string, expiresAt: Date | null = null): Promise<GroupInviteEntity> {
    return this.inviteRepo.save(
      this.inviteRepo.create({ groupId, type: 'LINK', token: this.newToken(), expiresAt, createdBy: userId })
    );
  }

  private newToken(): string {
    return randomBytes(32).toString('base64url');
  }

  private toLinkView(invite: GroupInviteEntity): InviteLinkView {
    return { token: invite.token, deepLink: `${INVITE_DEEP_LINK_PREFIX}${invite.token}`, expiresAt: invite.expiresAt };
  }

  private toQrView(invite: GroupInviteEntity): QrInviteView {
    const expiresAt = invite.expiresAt;
    let status: QrInviteStatus = 'ACTIVE';
    if (invite.revokedAt) {
      status = 'REVOKED';
    } else if (expiresAt.getTime() <= Date.now()) {
      status = 'EXPIRED';
    }

    return {
      id: invite.id,
      token: invite.token,
      expiresAt,
      qrPayload: `${INVITE_DEEP_LINK_PREFIX}${invite.token}`,
      status,
      createdAt: invite.createdAt
    };
  }
}
