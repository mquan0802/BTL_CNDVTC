import { SetMetadata } from '@nestjs/common';
import { GroupMemberRole } from '../constants/group-member-role.constant';

export const REQUIRE_GROUP_ROLE_KEY = 'requireGroupRole';

/** Đánh dấu endpoint chỉ OWNER của nhóm mới gọi được. Dùng cùng GroupMembershipGuard. */
export const RequireRole = (role: typeof GroupMemberRole.OWNER) => SetMetadata(REQUIRE_GROUP_ROLE_KEY, role);
