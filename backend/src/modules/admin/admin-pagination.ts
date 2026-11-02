import { isUUID } from 'class-validator';
import { SelectQueryBuilder } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';

export interface AdminPage<T> {
  rows: T[];
  nextCursor: string | null;
}

export function encodeIdCursor(id: string): string {
  return Buffer.from(id, 'utf8').toString('base64url');
}

export function decodeIdCursor(raw: string): string {
  const id = Buffer.from(raw, 'base64url').toString('utf8');
  if (!isUUID(id)) {
    throw new BusinessException('INVALID_CURSOR', 'cursor không hợp lệ');
  }
  return id;
}

/**
 * Phân trang keyset cho danh sách quản trị, mới tạo trước: (created_at DESC, id DESC).
 *
 * Cursor chỉ mang `id` của dòng cuối trang; mốc `created_at` được đọc lại từ DB bằng truy vấn
 * con. `created_at` lưu tới micro giây còn `Date` của JS chỉ giữ mili giây — nếu nhét thời điểm
 * vào cursor như `spent-at-cursor`, các dòng chênh nhau dưới 1ms ở ranh giới trang sẽ bị sót.
 *
 * @param table tên bảng thật của `alias` — chỉ truyền hằng số trong mã, không lấy từ request.
 */
export async function pageByNewest<T extends { id: string }>(
  qb: SelectQueryBuilder<T>,
  alias: string,
  table: string,
  page: { limit?: number; cursor?: string }
): Promise<AdminPage<T>> {
  const limit = page.limit ?? 20;

  qb.orderBy(`${alias}.createdAt`, 'DESC')
    .addOrderBy(`${alias}.id`, 'DESC')
    .take(limit + 1);

  if (page.cursor) {
    qb.andWhere(
      `(${alias}.createdAt, ${alias}.id) < (SELECT c.created_at, c.id FROM ${table} c WHERE c.id = :cursorId)`,
      { cursorId: decodeIdCursor(page.cursor) }
    );
  }

  const rows = await qb.getMany();
  const hasMore = rows.length > limit;
  const items = hasMore ? rows.slice(0, limit) : rows;

  return { rows: items, nextCursor: hasMore ? encodeIdCursor(items[items.length - 1].id) : null };
}
