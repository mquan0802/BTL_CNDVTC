import { SetMetadata } from '@nestjs/common';

export const REQUIRE_GROUP_ROLE_KEY = 'requireGroupRole';

/** Đánh dấu endpoint chỉ OWNER của nhóm mới gọi được. Dùng cùng GroupMembershipGuard. */
export const RequireRole = (role: 'OWNER') => SetMetadata(REQUIRE_GROUP_ROLE_KEY, role);
