/** Khoá duy nhất của nhóm ẩn: user_id sắp tăng, nối dấu phẩy — cùng tập người thì cùng khoá. */
export function hiddenMemberKey(userIds: string[]): string {
  return [...userIds].sort().join(',');
}

/** Tên nhóm ẩn = tên các thành viên, để mọi chỗ đang chèn `group.name` (thông báo, "Bạn cần trả") đọc được. */
export function hiddenGroupName(names: string[]): string {
  return names.join(', ').slice(0, 150);
}
