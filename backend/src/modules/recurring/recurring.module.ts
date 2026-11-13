import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { BalancesModule } from 'src/modules/balances/balances.module';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpensesModule } from 'src/modules/expenses/expenses.module';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { NotificationsModule } from 'src/modules/notifications/notifications.module';
import { UsersModule } from 'src/modules/users/users.module';
import { DebtRemindersService } from './debt-reminders.service';
import { DebtReminderSendEntity } from './entities/debt-reminder-send.entity';
import { PersonalDebtReminderEntity } from './entities/personal-debt-reminder.entity';
import { RecurringRuleEntity } from './entities/recurring-rule.entity';
import { RecurringRunEntity } from './entities/recurring-run.entity';
import { RecurringController } from './recurring.controller';
import { RecurringService } from './recurring.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      RecurringRuleEntity,
      RecurringRunEntity,
      DebtReminderSendEntity,
      PersonalDebtReminderEntity,
      GroupMemberEntity,
      ExpenseCategoryEntity
    ]),
    AuthModule,
    GroupsModule,
    BalancesModule,
    UsersModule,
    ExpensesModule,
    NotificationsModule
  ],
  controllers: [RecurringController],
  providers: [RecurringService, DebtRemindersService]
})
export class RecurringModule {}
