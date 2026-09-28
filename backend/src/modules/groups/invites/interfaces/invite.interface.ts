import type { UserSummary } from '../../../users/interfaces';
import type { GroupInviteType } from '../entities/group-invite.entity';

export interface InviteLinkView {
  token: string;
  deepLink: string;
  expiresAt: Date | null;
}

export type QrInviteStatus = 'ACTIVE' | 'EXPIRED' | 'REVOKED';

export interface QrInviteView {
  id: string;
  token: string;
  expiresAt: Date;
  qrPayload: string;
  status: QrInviteStatus;
  createdAt: Date;
}

/** Trả cho người chưa đăng nhập — cố ý không có groupId và danh sách thành viên. */
export interface InvitePreview {
  type: GroupInviteType;
  group: { name: string; avatarUrl: string | null; memberCount: number };
  expiresAt: Date | null;
}

export type AcceptInviteResult = { status: 'PENDING'; requestId: string } | { status: 'JOINED'; groupId: string };

export interface JoinRequestView {
  id: string;
  user: UserSummary;
  createdAt: Date;
}
