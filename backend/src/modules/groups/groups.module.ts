import { forwardRef, Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { LedgerModule } from '../ledger/ledger.module';
import { UsersModule } from '../users/users.module';
import { GroupMemberEntity } from './entities/group-member.entity';
import { GroupSettingsEntity } from './entities/group-settings.entity';
import { GroupEntity } from './entities/group.entity';
import { GroupMembershipGuard } from './guards/group-membership.guard';
import { GroupsController } from './groups.controller';
import { GroupsService } from './groups.service';
import { BALANCE_CHECKER } from './interfaces/balance-checker.interface';
import { NoopBalanceChecker } from './providers/noop-balance-checker.provider';

@Module({
  imports: [
    TypeOrmModule.forFeature([GroupEntity, GroupMemberEntity, GroupSettingsEntity]),
    AuthModule,
    UsersModule,
    // LedgerModule cũng import GroupsModule (cho GroupMembershipGuard) — vòng lặp
    // thật sự giữa hai module, phá bằng forwardRef ở cả hai phía (Mục 4, G1-7.3).
    forwardRef(() => LedgerModule)
  ],
  controllers: [GroupsController],
  providers: [
    GroupsService,
    GroupMembershipGuard,
    // TODO(G1-5): thay bằng BalancesService thật khi module balances xong.
    { provide: BALANCE_CHECKER, useClass: NoopBalanceChecker }
  ],
  exports: [GroupsService, GroupMembershipGuard, BALANCE_CHECKER]
})
export class GroupsModule {}
