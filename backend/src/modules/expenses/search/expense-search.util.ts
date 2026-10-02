/** Escape \, % và _ trước khi ghép vào mẫu ILIKE, để người dùng gõ "50%" không bị hiểu thành wildcard. */
export function escapeLikePattern(raw: string): string {
  return raw.replace(/[\\%_]/g, (ch) => `\\${ch}`);
}
