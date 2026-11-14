import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { NotificationsModule } from '../../notifications/notifications.module';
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
import { NotificationsJoinRequestNotifier } from './providers/notifications-join-request-notifier.provider';

@Module({
  imports: [
    TypeOrmModule.forFeature([GroupInviteEntity, GroupJoinRequestEntity, GroupEntity, GroupMemberEntity]),
    GroupsModule,
    UsersModule,
    NotificationsModule
  ],
  controllers: [InvitesController, GroupInvitesController],
  providers: [
    GroupInvitesService,
    JoinRequestsService,
    { provide: JOIN_REQUEST_NOTIFIER, useClass: NotificationsJoinRequestNotifier }
  ]
})
export class GroupInvitesModule {}
