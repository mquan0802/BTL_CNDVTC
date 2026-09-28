/* eslint-disable @typescript-eslint/unbound-method */
import { GUARDS_METADATA } from '@nestjs/common/constants';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard';
import { REQUIRE_GROUP_ROLE_KEY } from '../decorators/require-role.decorator';
import { GroupMembershipGuard } from '../guards/group-membership.guard';
import { GroupInvitesController } from './group-invites.controller';
import { InvitesController } from './invites.controller';

function guardsOf(target: object): unknown[] {
  return (Reflect.getMetadata(GUARDS_METADATA, target) as unknown[] | undefined) ?? [];
}

function roleOf(handler: object): unknown {
  return Reflect.getMetadata(REQUIRE_GROUP_ROLE_KEY, handler) as unknown;
}

describe('Invite controllers — phân quyền', () => {
  it('GET /invites/:token không gắn guard nào (xem trước công khai)', () => {
    expect(guardsOf(InvitesController)).toEqual([]);
    expect(guardsOf(InvitesController.prototype.preview)).toEqual([]);
  });

  it('POST /invites/:token/accept bắt buộc đăng nhập', () => {
    expect(guardsOf(InvitesController.prototype.accept)).toContain(JwtAuthGuard);
  });

  it('mọi route dưới /groups/:id đều qua JwtAuthGuard và GroupMembershipGuard', () => {
    expect(guardsOf(GroupInvitesController)).toEqual([JwtAuthGuard, GroupMembershipGuard]);
  });

  it.each([
    'rotateInviteLink',
    'createQrInvite',
    'listQrInvites',
    'revokeQrInvite',
    'listJoinRequests',
    'approveJoinRequest',
    'rejectJoinRequest'
  ] as const)('%s chỉ dành cho OWNER', (handler) => {
    expect(roleOf(GroupInvitesController.prototype[handler])).toBe('OWNER');
  });

  it('getInviteLink dùng được cho mọi thành viên đang hoạt động, không riêng OWNER (Mục 7.2)', () => {
    expect(roleOf(GroupInvitesController.prototype.getInviteLink)).toBeUndefined();
  });
});
