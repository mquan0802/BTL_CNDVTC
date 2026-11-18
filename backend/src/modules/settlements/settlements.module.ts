import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { BalancesModule } from '../balances/balances.module';
import { ExpensesModule } from '../expenses/expenses.module';
import { GroupsModule } from '../groups/groups.module';
import { LedgerModule } from '../ledger/ledger.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { UsersModule } from '../users/users.module';
import { SettlementEntity } from './entities/settlement.entity';
import { SettlementsController } from './settlements.controller';
import { SettlementsService } from './settlements.service';

/** Module thanh toán (G1-6). Export `SettlementsService` để G3-2 (webhook) gọi `completeSettlement`. */
@Module({
  imports: [
    TypeOrmModule.forFeature([SettlementEntity]),
    AuthModule,
    GroupsModule,
    BalancesModule,
    ExpensesModule,
    LedgerModule,
    NotificationsModule,
    UsersModule
  ],
  controllers: [SettlementsController],
  providers: [SettlementsService],
  exports: [SettlementsService]
})
export class SettlementsModule {}
