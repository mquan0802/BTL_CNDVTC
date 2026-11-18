import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BalancesModule } from '../balances/balances.module';
import { FriendshipsModule } from '../friendships/friendships.module';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupSettingsEntity } from '../groups/entities/group-settings.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { UsersModule } from '../users/users.module';
import { HiddenGroupsController } from './hidden-groups.controller';
import { HiddenGroupsService } from './hidden-groups.service';

/** Module riêng (không nằm trong GroupsModule) vì cần BalancesModule, mà BalancesModule đã import GroupsModule. */
@Module({
  imports: [
    TypeOrmModule.forFeature([GroupEntity, GroupMemberEntity, GroupSettingsEntity]),
    BalancesModule,
    FriendshipsModule,
    UsersModule
  ],
  controllers: [HiddenGroupsController],
  providers: [HiddenGroupsService]
})
export class HiddenGroupsModule {}
