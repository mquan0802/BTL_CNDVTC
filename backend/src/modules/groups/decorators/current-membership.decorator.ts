import { createParamDecorator, ExecutionContext } from '@nestjs/common';
import { GroupMemberEntity } from '../entities/group-member.entity';

/** Lấy tư cách thành viên hiện tại từ request sau khi đã qua GroupMembershipGuard. */
export const CurrentMembership = createParamDecorator((_data: unknown, ctx: ExecutionContext): GroupMemberEntity => {
  const request = ctx.switchToHttp().getRequest<{ groupMembership: GroupMemberEntity }>();
  return request.groupMembership;
});
