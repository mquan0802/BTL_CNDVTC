import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { GroupMemberRole } from '../constants/group-member-role.constant';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsService } from '../groups.service';
import { REQUIRE_GROUP_ROLE_KEY } from '../decorators/require-role.decorator';

interface RequestWithGroupContext {
  user: { id: string };
  params: { id: string };
  groupMembership?: GroupMemberEntity;
}

@Injectable()
export class GroupMembershipGuard implements CanActivate {
  constructor(
    private readonly groupsService: GroupsService,
    private readonly reflector: Reflector
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<RequestWithGroupContext>();
    const groupId = request.params.id;

    const membership = await this.groupsService.getMembership(groupId, request.user.id);
    if (!membership) {
      throw new ForbiddenException('Bạn không phải thành viên của nhóm này');
    }

    const requiredRole = this.reflector.get<typeof GroupMemberRole.OWNER | undefined>(
      REQUIRE_GROUP_ROLE_KEY,
      context.getHandler()
    );
    if (requiredRole && membership.role !== requiredRole) {
      throw new ForbiddenException('Chỉ chủ nhóm mới thực hiện được thao tác này');
    }

    request.groupMembership = membership;
    return true;
  }
}
