import { GUARDS_METADATA } from '@nestjs/common/constants';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { SyncController } from './sync.controller';

describe('SyncController', () => {
  it('chỉ thành viên nhóm gọi được (JwtAuthGuard + GroupMembershipGuard)', () => {
    const guards = (Reflect.getMetadata(GUARDS_METADATA, SyncController) as unknown[] | undefined) ?? [];
    expect(guards).toEqual([JwtAuthGuard, GroupMembershipGuard]);
  });
});
