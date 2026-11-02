import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AdminGuard } from '../admin/guards/admin.guard';
import { AuthModule } from '../auth/auth.module';
import { GroupsModule } from '../groups/groups.module';
import { SettlementsModule } from '../settlements/settlements.module';
import { UsersModule } from '../users/users.module';
import { AdminBankRulesController } from './admin-bank-rules.controller';
import { BankNotificationsController } from './bank-notifications.controller';
import { BankNotificationsService } from './bank-notifications.service';
import { BankRulesController } from './bank-rules.controller';
import { BankRulesService } from './bank-rules.service';
import { BankRuleEntity } from './entities/bank-rule.entity';
import { ListenerDeviceUserEntity } from './entities/listener-device-user.entity';
import { ListenerDeviceEntity } from './entities/listener-device.entity';
import { PaymentIntentEntity } from './entities/payment-intent.entity';
import { WebhookEventEntity } from './entities/webhook-event.entity';
import { ListenerDevicesController } from './listener-devices.controller';
import { ListenerDevicesService } from './listener-devices.service';
import { PaymentIntentsController } from './payment-intents.controller';
import { PaymentIntentsService } from './payment-intents.service';
import { ReconciliationService } from './reconciliation.service';
import { RefCodePrefixesLoader } from './ref-code-prefixes.loader';

/**
 * Module "Thanh toán trong hệ thống" (spec cổng lắng nghe thông báo ngân hàng): sinh mã VietQR,
 * danh tính thiết bị lắng nghe, cấu hình ngân hàng, và cổng nhận sự kiện ngân hàng với bốn lớp
 * phòng vệ + đối soát. Đường xác nhận thủ công (`SettlementsService.markPaid` / `confirm`) luôn
 * còn nguyên — listener là thứ tăng tốc, không phải điều kiện để hệ thống chạy (Mục 9.3).
 */
@Module({
  imports: [
    TypeOrmModule.forFeature([
      PaymentIntentEntity,
      ListenerDeviceEntity,
      ListenerDeviceUserEntity,
      BankRuleEntity,
      WebhookEventEntity
    ]),
    AuthModule,
    GroupsModule,
    SettlementsModule,
    UsersModule
  ],
  controllers: [
    PaymentIntentsController,
    ListenerDevicesController,
    BankRulesController,
    AdminBankRulesController,
    BankNotificationsController
  ],
  providers: [
    PaymentIntentsService,
    ListenerDevicesService,
    BankRulesService,
    AdminGuard,
    ReconciliationService,
    BankNotificationsService,
    RefCodePrefixesLoader
  ]
})
export class PaymentsModule {}
