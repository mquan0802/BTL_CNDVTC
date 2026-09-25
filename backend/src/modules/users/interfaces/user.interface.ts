export interface UserSummary {
  id: string;
  displayName: string;
  avatarUrl: string | null;
}

export interface OwnProfile extends UserSummary {
  email: string;
  status: 'ACTIVE' | 'LOCKED';
  isAdmin: boolean;
  createdAt: Date;
  updatedAt: Date;
}

export interface PayoutAccount {
  bankCode: string;
  accountNumber: string;
  accountName: string;
}
