/** Giá trị hợp lệ cho `GroupMemberEntity.role`. */
export const GroupMemberRole = {
  OWNER: 'OWNER',
  MEMBER: 'MEMBER'
} as const;

export type GroupMemberRole = (typeof GroupMemberRole)[keyof typeof GroupMemberRole];
