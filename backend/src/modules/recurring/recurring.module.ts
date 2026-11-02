import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpensesModule } from 'src/modules/expenses/expenses.module';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { NotificationsModule } from 'src/modules/notifications/notifications.module';
import { RecurringRuleEntity } from './entities/recurring-rule.entity';
import { RecurringRunEntity } from './entities/recurring-run.entity';
import { RecurringController } from './recurring.controller';
import { RecurringService } from './recurring.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([RecurringRuleEntity, RecurringRunEntity, GroupMemberEntity, ExpenseCategoryEntity]),
    AuthModule,
    GroupsModule,
    ExpensesModule,
    NotificationsModule
  ],
  controllers: [RecurringController],
  providers: [RecurringService]
})
export class RecurringModule {}
