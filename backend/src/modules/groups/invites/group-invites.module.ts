import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UsersModule } from '../../users/users.module';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupEntity } from '../entities/group.entity';
import { GroupsModule } from '../groups.module';
import { GroupInviteEntity } from './entities/group-invite.entity';
import { GroupJoinRequestEntity } from './entities/group-join-request.entity';
import { GroupInvitesController } from './group-invites.controller';
import { GroupInvitesService } from './group-invites.service';
import { JOIN_REQUEST_NOTIFIER } from './interfaces/join-request-notifier.interface';
import { InvitesController } from './invites.controller';
import { JoinRequestsService } from './join-requests.service';
import { NoopJoinRequestNotifier } from './providers/noop-join-request-notifier.provider';

@Module({
  imports: [
    TypeOrmModule.forFeature([GroupInviteEntity, GroupJoinRequestEntity, GroupEntity, GroupMemberEntity]),
    GroupsModule,
    UsersModule
  ],
  controllers: [InvitesController, GroupInvitesController],
  providers: [
    GroupInvitesService,
    JoinRequestsService,
    // TODO(G3-3): thay bằng cài đặt đẩy job hàng đợi thật.
    { provide: JOIN_REQUEST_NOTIFIER, useClass: NoopJoinRequestNotifier }
  ]
})
export class GroupInvitesModule {}
