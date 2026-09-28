import { LedgerEntryType } from '../enums/ledger-entry-type.enum';

/**
 * Payload dùng khi module khác muốn ghi một bản vào nhật ký nhóm.
 * Thiết kế append-only: không có update/delete (QT-10).
 */
export interface AppendLedgerEntry {
  groupId: string;
  actorId: string;
  type: LedgerEntryType;
  /** Dữ liệu bổ sung tuỳ loại sự kiện (JSON tự do). */
  meta?: Record<string, unknown>;
}
