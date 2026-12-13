import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AdminGuard } from '../admin/guards/admin.guard';
import { UserEntity } from '../auth/entities/user.entity';
import { IdentityModule } from '../identity/identity.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { AdminCreditSharingController } from './admin-credit-sharing.controller';
import { CreditSharingController } from './credit-sharing.controller';
import { CreditSharingService } from './credit-sharing.service';
import { ConsentEventEntity } from './entities/consent-event.entity';
import { CreditShareConsentEntity } from './entities/credit-share-consent.entity';
import { LenderEntity } from './entities/lender.entity';
import { PartnerKeyGuard } from './partner-key.guard';
import { PartnerController } from './partner.controller';

@Module({
  imports: [
    TypeOrmModule.forFeature([LenderEntity, CreditShareConsentEntity, ConsentEventEntity, UserEntity]),
    IdentityModule,
    NotificationsModule
  ],
  controllers: [CreditSharingController, PartnerController, AdminCreditSharingController],
  providers: [CreditSharingService, PartnerKeyGuard, AdminGuard]
})
export class CreditSharingModule {}
