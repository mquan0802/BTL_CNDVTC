import { GroupMemberRole } from '../constants/group-member-role.constant';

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
}

export interface GroupDetail extends GroupSummary {
  members: GroupMemberSummary[];
}
