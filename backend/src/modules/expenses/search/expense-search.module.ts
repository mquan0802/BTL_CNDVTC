import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { ExpenseSearchController } from './expense-search.controller';
import { ExpenseSearchService } from './expense-search.service';

@Module({
  imports: [TypeOrmModule.forFeature([ExpenseEntity, ExpenseShareEntity]), AuthModule, GroupsModule],
  controllers: [ExpenseSearchController],
  providers: [ExpenseSearchService],
  exports: [ExpenseSearchService]
})
export class ExpenseSearchModule {}
