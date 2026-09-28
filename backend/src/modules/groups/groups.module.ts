import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { UsersModule } from '../users/users.module';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsController } from './groups.controller';
import { GroupsService } from './groups.service';

@Module({
  imports: [TypeOrmModule.forFeature([GroupEntity, GroupMemberEntity]), AuthModule, UsersModule],
  controllers: [GroupsController],
  providers: [GroupsService, GroupMembershipGuard],
  exports: [GroupsService]
})
export class GroupsModule {}
