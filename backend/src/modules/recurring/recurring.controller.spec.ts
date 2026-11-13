import { ExecutionContext, ForbiddenException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { REQUIRE_GROUP_ROLE_KEY } from 'src/modules/groups/decorators/require-role.decorator';
import { GroupsService } from 'src/modules/groups/groups.service';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { RecurringController } from './recurring.controller';

const createRuleHandler = Object.getOwnPropertyDescriptor(RecurringController.prototype, 'createRule')?.value as (
  this: void
) => void;

describe('RecurringController authorization', () => {
  it('rejects a regular MEMBER creating recurring rules with 403', async () => {
    const groupsService = {
      getMembership: jest.fn().mockResolvedValue({
        id: 'member-id',
        groupId: 'group-id',
        userId: 'member-user-id',
        role: 'MEMBER'
      })
    } as unknown as GroupsService;
    const request = { params: { id: 'group-id' }, user: { id: 'member-user-id' } };
    const context = {
      switchToHttp: () => ({ getRequest: () => request }),
      getHandler: () => createRuleHandler
    } as unknown as ExecutionContext;
    const guard = new GroupMembershipGuard(groupsService, new Reflector());

    expect(Reflect.getMetadata(REQUIRE_GROUP_ROLE_KEY, createRuleHandler)).toBe('OWNER');
    await expect(guard.canActivate(context)).rejects.toThrow(ForbiddenException);
  });

  it.each(['remindDebtors', 'listDebtors'])('%s: mọi thành viên gọi được, không yêu cầu vai trò chủ nhóm', (name) => {
    const handler = Object.getOwnPropertyDescriptor(RecurringController.prototype, name)?.value as () => void;
    expect(handler).toBeDefined();
    expect(Reflect.getMetadata(REQUIRE_GROUP_ROLE_KEY, handler)).toBeUndefined();
  });
});
