import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';

import configuration from './config/configuration';
import { envValidationSchema } from './config/env.validation';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';
import { AuthModule } from './modules/auth/auth.module';
import { BalancesModule } from './modules/balances/balances.module';
import { BalancesService } from './modules/balances/balances.service';
import { ExpensesModule } from './modules/expenses/expenses.module';
import { GroupsModule } from './modules/groups/groups.module';
import { BALANCE_CHECKER } from './modules/groups/interfaces/balance-checker.interface';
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
    SharedModule,
    DatabaseModule,
    HealthModule,
    AuthModule,
    UploadModule,
    UsersModule,
    GroupsModule,
    ExpensesModule,
    BalancesModule
  ],
  providers: [
    // G1-5: Cung cấp BALANCE_CHECKER (interface do GroupsModule định nghĩa)
    // bằng implement thật từ BalancesService. Đặt ở AppModule để phá vòng
    // phụ thuộc BalancesModule ↔ GroupsModule (BalancesModule vẫn import
    // GroupsModule bình thường, GroupsModule không import BalancesModule).
    {
      provide: BALANCE_CHECKER,
      useFactory: (balancesService: BalancesService) => balancesService,
      inject: [BalancesService]
    }
  ]
})
export class AppModule {}
