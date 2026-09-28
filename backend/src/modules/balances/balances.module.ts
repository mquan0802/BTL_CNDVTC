import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { UsersModule } from 'src/modules/users/users.module';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { BalancesController } from './balances.controller';
import { BalancesService } from './balances.service';
import { SettlementBalanceViewEntity } from './entities/settlement-view.entity';
import { BALANCE_CHECKER } from 'src/modules/groups/interfaces/balance-checker.interface';

@Module({
  imports: [
    TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity, SettlementBalanceViewEntity, GroupMemberEntity]),
    AuthModule,
    GroupsModule,
    UsersModule
  ],
  controllers: [BalancesController],
  providers: [
    BalancesService,
    // G1-5: Thay thế cài đặt giả NoopBalanceChecker ở G1-3 bằng cài đặt thật
    { provide: BALANCE_CHECKER, useExisting: BalancesService }
  ],
  exports: [BalancesService]
})
export class BalancesModule {}
