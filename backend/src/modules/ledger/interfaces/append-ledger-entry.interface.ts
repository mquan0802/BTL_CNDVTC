import { LedgerEntryType } from '../enums/ledger-entry-type.enum';

/**
 * Payload dùng khi module khác muốn ghi một bản vào nhật ký nhóm.
 * Thiết kế append-only: không có update/delete (QT-10).
 *
 * `targetType` để kiểu `string` (không ràng theo `LedgerTargetType`) vì các
 * module tương lai (expenses, settlements...) sẽ tự thêm loại target riêng —
 * `LedgerTargetType` chỉ liệt kê các giá trị module groups đang dùng.
 */
export interface AppendLedgerEntry {
  groupId: string;
  actorUserId: string;
  action: LedgerEntryType;
  targetType: string;
  targetId: string;
  /** Ảnh chụp dữ liệu trước khi thay đổi. Bỏ trống nếu là bản ghi tạo mới. */
  beforeData?: Record<string, unknown> | null;
  /** Ảnh chụp dữ liệu sau khi thay đổi. */
  afterData?: Record<string, unknown> | null;
}
