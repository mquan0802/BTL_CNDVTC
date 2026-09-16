export const UserStatus = {
  LOCKED: 'LOCKED',
  ACTIVE: 'ACTIVE'
} as const;

export type UserStatusType = (typeof UserStatus)[keyof typeof UserStatus];
