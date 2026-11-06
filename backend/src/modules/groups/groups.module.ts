import { forwardRef, Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';

import { AuthModule } from '../auth/auth.module';
import { BalancesModule } from '../balances/balances.module';
import { LedgerModule } from '../ledger/ledger.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { UsersModule } from '../users/users.module';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { GroupSettingsEntity } from './entities/group-settings.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsController } from './groups.controller';
import { GroupsService } from './groups.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      GroupEntity,
      GroupMemberEntity,
      GroupSettingsEntity,
      GroupLabelEntity,
      GroupLabelMapEntity
    ]),
    AuthModule,
    UsersModule,
    NotificationsModule,
    forwardRef(() => BalancesModule),
    // LedgerModule cũng import GroupsModule (cho GroupMembershipGuard) — vòng lặp
    // thật sự giữa hai module, phá bằng forwardRef ở cả hai phía (Mục 4, G1-7.3).
    forwardRef(() => LedgerModule)
  ],
  controllers: [GroupsController],
  providers: [GroupsService, GroupMembershipGuard],
  exports: [GroupsService, GroupMembershipGuard]
})
export class GroupsModule {}
