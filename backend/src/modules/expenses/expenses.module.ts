import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { LedgerModule } from 'src/modules/ledger/ledger.module';
import { NotificationsModule } from 'src/modules/notifications/notifications.module';
import { ExpenseCategoriesController } from './expense-categories.controller';
import { ExpenseCategoriesService } from './expense-categories.service';
import { ExpensesController } from './expenses.controller';
import { ExpensesService } from './expenses.service';
import { ExpenseEntity } from './entities/expense.entity';
import { ExpenseShareEntity } from './entities/expense-share.entity';
import { ExpenseApprovalEntity } from './entities/expense-approval.entity';
import { ExpenseCategoryEntity } from './entities/expense-category.entity';
import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      ExpenseEntity,
      ExpenseShareEntity,
      ExpenseApprovalEntity,
      ExpenseCategoryEntity,
      IdempotencyKeyEntity
    ]),
    AuthModule,
    GroupsModule,
    LedgerModule,
    NotificationsModule
  ],
  controllers: [ExpensesController, ExpenseCategoriesController],
  providers: [ExpensesService, ExpenseCategoriesService],
  exports: [ExpensesService]
})
export class ExpensesModule {}
