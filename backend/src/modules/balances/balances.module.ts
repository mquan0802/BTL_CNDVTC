import { forwardRef, Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from '../groups/groups.module';
import { UsersModule } from 'src/modules/users/users.module';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { BalancesController } from './balances.controller';
import { BalancesService } from './balances.service';
import { SettlementBalanceViewEntity } from './entities/settlement-view.entity';
import { BALANCE_CHECKER } from '../groups/interfaces/balance-checker.interface';

@Module({
  imports: [
    TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity, SettlementBalanceViewEntity, GroupMemberEntity]),
    AuthModule,
    forwardRef(() => GroupsModule),
    UsersModule
  ],
  controllers: [BalancesController],
  providers: [
    BalancesService,
    // Cài đặt thật cho interface BalanceChecker (xem comment ở interface đó) — thay chỗ
    // G1-3 từng tiêm cài đặt giả trước khi module này tồn tại.
    { provide: BALANCE_CHECKER, useExisting: BalancesService }
  ],
  exports: [BalancesService, BALANCE_CHECKER]
})
export class BalancesModule {}
