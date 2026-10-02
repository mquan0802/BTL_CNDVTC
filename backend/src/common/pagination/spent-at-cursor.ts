import { BusinessException } from 'src/common/exceptions/business.exception';

export interface SpentAtCursor {
  spentAt: Date;
  id: string;
}

/**
 * Cursor dùng chung cho mọi danh sách khoản chi sắp theo (spentAt DESC, id DESC)
 * — danh sách đơn giản của ExpensesService và tìm kiếm có lọc của
 * ExpenseSearchService đều cần cùng định dạng này.
 */
export function encodeSpentAtCursor(spentAt: Date, id: string): string {
  return Buffer.from(JSON.stringify({ spentAt: spentAt.toISOString(), id }), 'utf8').toString('base64url');
}

export function decodeSpentAtCursor(raw: string): SpentAtCursor {
  try {
    const cursor = JSON.parse(Buffer.from(raw, 'base64url').toString('utf8')) as { spentAt: string; id: string };
    const spentAt = new Date(cursor.spentAt);
    if (typeof cursor.id === 'string' && !Number.isNaN(spentAt.getTime())) {
      return { spentAt, id: cursor.id };
    }
  } catch {
    // rơi xuống lỗi chung bên dưới
  }
  throw new BusinessException('INVALID_CURSOR', 'cursor không hợp lệ');
}
