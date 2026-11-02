import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { UserEntity } from '../auth/entities/user.entity';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { AdminGroupsController } from './admin-groups.controller';
import { AdminGroupsService } from './admin-groups.service';
import { AdminShareChannelsController } from './admin-share-channels.controller';
import { AdminUsersController } from './admin-users.controller';
import { AdminUsersService } from './admin-users.service';
import { ShareChannelEntity } from './entities/share-channel.entity';
import { AdminGuard } from './guards/admin.guard';
import { ShareChannelsController } from './share-channels.controller';
import { ShareChannelsService } from './share-channels.service';

@Module({
  imports: [TypeOrmModule.forFeature([ShareChannelEntity, UserEntity, GroupEntity, GroupMemberEntity]), AuthModule],
  controllers: [ShareChannelsController, AdminShareChannelsController, AdminUsersController, AdminGroupsController],
  providers: [ShareChannelsService, AdminUsersService, AdminGroupsService, AdminGuard]
})
export class AdminModule {}
