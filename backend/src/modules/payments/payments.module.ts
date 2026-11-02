import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { GroupsModule } from '../groups/groups.module';
import { SettlementsModule } from '../settlements/settlements.module';
import { UsersModule } from '../users/users.module';
import { PaymentIntentEntity } from './entities/payment-intent.entity';
import { PaymentIntentsController } from './payment-intents.controller';
import { PaymentIntentsService } from './payment-intents.service';

/**
 * Module "Thanh toán trong hệ thống" — chỉ phần sinh mã VietQR cho một
 * settlement đã có. Bộ lắng nghe thông báo ngân hàng và đối soát tự động
 * (gói G3-2′ trong spec cổng lắng nghe) là một module riêng, chưa xây ở đây;
 * sau khi quét mã, người trả vẫn xác nhận qua đường thủ công đã có sẵn
 * (`SettlementsService.markPaid` / `confirm`).
 */
@Module({
  imports: [TypeOrmModule.forFeature([PaymentIntentEntity]), AuthModule, GroupsModule, SettlementsModule, UsersModule],
  controllers: [PaymentIntentsController],
  providers: [PaymentIntentsService]
})
export class PaymentsModule {}
