import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ScheduleModule } from '@nestjs/schedule';

import configuration from './config/configuration';
import { envValidationSchema } from './config/env.validation';
import { UuidParamsGuard } from './common/guards/uuid-params.guard';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';
import { AdminModule } from './modules/admin/admin.module';
import { AppLinksController } from './modules/app-links/app-links.controller';
import { AuthModule } from './modules/auth/auth.module';
import { BalancesModule } from './modules/balances/balances.module';
import { ExpensesModule } from './modules/expenses/expenses.module';
import { ExpenseSearchModule } from './modules/expenses/search/expense-search.module';
import { FeedbackModule } from './modules/feedback/feedback.module';
import { FriendshipsModule } from './modules/friendships/friendships.module';
import { GroupInvitesModule } from './modules/groups/invites/group-invites.module';
import { GroupsModule } from './modules/groups/groups.module';
import { LabelsModule } from './modules/groups/labels.module';
import { LedgerModule } from './modules/ledger/ledger.module';
import { OwnershipModule } from './modules/groups/ownership/ownership.module';
import { CreditSharingModule } from './modules/credit-sharing/credit-sharing.module';
import { IdentityModule } from './modules/identity/identity.module';
import { HiddenGroupsModule } from './modules/hidden-groups/hidden-groups.module';
import { PaymentsModule } from './modules/payments/payments.module';
import { RecurringModule } from './modules/recurring/recurring.module';
import { NotificationsModule } from './modules/notifications/notifications.module';
import { SettlementsModule } from './modules/settlements/settlements.module';
import { StatisticsModule } from './modules/statistics/statistics.module';
import { SyncModule } from './modules/sync/sync.module';
import { UploadModule } from './modules/upload/upload.module';
import { UsersModule } from './modules/users/users.module';
import { SharedModule } from './shared/shared.module';

/**
 * Module gốc của ứng dụng.
 *
 * Ở đây chỉ khai báo hạ tầng dùng chung. Các module nghiệp vụ
 * (auth, users, groups, expenses, settlements, payments, notifications...)
 * do từng người phụ trách tự tạo và thêm vào mảng `imports` bên dưới.
 */
@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      load: [configuration],
      validationSchema: envValidationSchema,
      validationOptions: {
        abortEarly: false
      }
    }),
    ScheduleModule.forRoot(),
    SharedModule,
    DatabaseModule,
    HealthModule,
    AuthModule,
    UploadModule,
    UsersModule,
    IdentityModule,
    CreditSharingModule,
    GroupsModule,
    LabelsModule,
    GroupInvitesModule,
    OwnershipModule,
    HiddenGroupsModule,
    FriendshipsModule,
    AdminModule,
    FeedbackModule,
    LedgerModule,
    ExpensesModule,
    ExpenseSearchModule,
    SyncModule,
    BalancesModule,
    SettlementsModule,
    StatisticsModule,
    PaymentsModule,
    RecurringModule,
    NotificationsModule
    // >>> Các module nghiệp vụ được thêm vào đây <<<
  ],
  controllers: [AppLinksController],
  providers: [{ provide: APP_GUARD, useClass: UuidParamsGuard }]
})
export class AppModule {}
