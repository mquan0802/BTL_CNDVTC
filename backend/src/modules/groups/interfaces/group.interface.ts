export interface GroupMemberSummary {
  id: string;
  userId: string;
  displayName: string;
  avatarUrl: string | null;
  role: 'OWNER' | 'MEMBER';
  joinedAt: Date;
}

export interface GroupSummary {
  id: string;
  name: string;
  avatarUrl: string | null;
  status: 'ACTIVE' | 'ARCHIVED';
  myRole: 'OWNER' | 'MEMBER';
  joinApproval: 'REQUIRED' | 'AUTO';
}

export interface GroupDetail extends GroupSummary {
  members: GroupMemberSummary[];
}
