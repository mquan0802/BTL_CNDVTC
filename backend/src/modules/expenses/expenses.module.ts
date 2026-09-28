import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { ExpensesController } from './expenses.controller';
import { ExpensesService } from './expenses.service';
import { ExpenseEntity } from './entities/expense.entity';
import { ExpenseShareEntity } from './entities/expense-share.entity';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { ExpenseCategoryEntity } from './entities/expense-category.entity';

@Module({
  imports: [
    TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity, LedgerEntryEntity, ExpenseCategoryEntity]),
    AuthModule,
    GroupsModule
  ],
  controllers: [ExpensesController],
  providers: [ExpensesService],
  exports: [ExpensesService]
})
export class ExpensesModule {}
