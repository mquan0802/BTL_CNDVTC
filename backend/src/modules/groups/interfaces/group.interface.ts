import { GroupMemberRole } from '../constants/group-member-role.constant';

export interface GroupLabelSummary {
  id: string;
  title: string;
  icon: string | null;
  color: string | null;
  createdAt: Date;
}

export interface GroupMemberSummary {
  id: string;
  userId: string;
  displayName: string;
  avatarUrl: string | null;
  role: GroupMemberRole;
  joinedAt: Date;
}

export interface GroupSummary {
  id: string;
  name: string;
  avatarUrl: string | null;
  status: 'ACTIVE' | 'ARCHIVED';
  myRole: GroupMemberRole;
  joinApproval: 'REQUIRED' | 'AUTO';
  labels: GroupLabelSummary[];
}

/** Chỉ dùng cho danh sách nhóm của chính mình — kèm số dư của mình trong từng nhóm. */
export interface MyGroupSummary extends GroupSummary {
  /** MoneyString, có dấu. Dương = nhóm đang nợ mình (mình cần nhận), âm = mình đang nợ nhóm, 0 = cân bằng. */
  myBalance: string;
}

export interface GroupDetail extends GroupSummary {
  kind: 'GROUP' | 'HIDDEN';
  members: GroupMemberSummary[];
}
