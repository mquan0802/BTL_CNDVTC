import { BadRequestException } from '@nestjs/common';

/**
 * Con trỏ keyset (thời điểm DESC, id DESC) giữ thời điểm ở dạng text của Postgres (`col::text`), không qua `Date`
 * của JS — Date chỉ giữ mili giây, Postgres giữ micro giây, so lại bằng Date sẽ lặp hoặc sót dòng.
 */
export function encodeTimestampTextCursor(timestampText: string, id: string): string {
  return Buffer.from(`${timestampText}|${id}`, 'utf8').toString('base64url');
}

/** Trả `[null, null]` khi không có con trỏ — truyền thẳng làm tham số `$n::timestamptz IS NULL`. */
export function decodeTimestampTextCursor(cursor?: string): [string, string] | [null, null] {
  if (!cursor) return [null, null];
  const [ts, id] = Buffer.from(cursor, 'base64url').toString('utf8').split('|');
  if (!ts || !id || !/^[0-9a-f-]{36}$/i.test(id)) throw new BadRequestException('cursor không hợp lệ');
  return [ts, id];
}
