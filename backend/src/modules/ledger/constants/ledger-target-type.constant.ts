/** Giá trị hợp lệ cho `LedgerEntryEntity.targetType` — loại bản ghi mà `targetId` trỏ tới. */
export const LedgerTargetType = {
  GROUP: 'group',
  GROUP_MEMBER: 'group_member',
  EXPENSE: 'expense'
} as const;

export type LedgerTargetType = (typeof LedgerTargetType)[keyof typeof LedgerTargetType];
