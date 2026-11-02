import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { StatisticsController } from './statistics.controller';
import { StatisticsService } from './statistics.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      ExpenseEntity,
      ExpenseShareEntity,
      ExpenseCategoryEntity,
      GroupMemberEntity,
      GroupEntity,
      UserEntity
    ]),
    AuthModule,
    GroupsModule
  ],
  controllers: [StatisticsController],
  providers: [StatisticsService]
})
export class StatisticsModule {}
