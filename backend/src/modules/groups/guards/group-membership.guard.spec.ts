import { ForbiddenException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { GroupMembershipGuard } from './group-membership.guard';

interface FakeRequest {
  params: { id: string };
  user: { id: string };
  groupMembership?: GroupMemberEntity;
}

function makeContext(request: FakeRequest) {
  return {
    switchToHttp: () => ({ getRequest: () => request }),
    getHandler: () => jest.fn()
  } as unknown as Parameters<GroupMembershipGuard['canActivate']>[0];
}

describe('GroupMembershipGuard', () => {
  let guard: GroupMembershipGuard;
  let groupsService: jest.Mocked<Pick<GroupsService, 'getMembership'>>;
  let reflector: jest.Mocked<Pick<Reflector, 'get'>>;

  beforeEach(() => {
    groupsService = { getMembership: jest.fn() };
    reflector = { get: jest.fn() };
    guard = new GroupMembershipGuard(groupsService as unknown as GroupsService, reflector as unknown as Reflector);
  });

  it('rejects a caller with no active membership in the group', async () => {
    groupsService.getMembership.mockResolvedValue(null);

    await expect(
      guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'stranger' } }))
    ).rejects.toThrow(ForbiddenException);
  });

  it('allows a member when the endpoint requires no specific role', async () => {
    groupsService.getMembership.mockResolvedValue({ id: 'member-1', role: 'MEMBER' } as GroupMemberEntity);
    reflector.get.mockReturnValue(undefined);

    await expect(guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'user-1' } }))).resolves.toBe(
      true
    );
  });

  it('rejects a MEMBER on an endpoint that requires OWNER', async () => {
    groupsService.getMembership.mockResolvedValue({ id: 'member-1', role: 'MEMBER' } as GroupMemberEntity);
    reflector.get.mockReturnValue('OWNER');

    await expect(guard.canActivate(makeContext({ params: { id: 'group-1' }, user: { id: 'user-1' } }))).rejects.toThrow(
      ForbiddenException
    );
  });

  it('allows an OWNER on an endpoint that requires OWNER and attaches the membership to the request', async () => {
    const membership = { id: 'member-1', role: 'OWNER' } as GroupMemberEntity;
    groupsService.getMembership.mockResolvedValue(membership);
    reflector.get.mockReturnValue('OWNER');
    const request: FakeRequest = { params: { id: 'group-1' }, user: { id: 'user-1' } };

    await expect(guard.canActivate(makeContext(request))).resolves.toBe(true);
    expect(request.groupMembership).toBe(membership);
  });
});
