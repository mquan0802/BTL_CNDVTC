import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AdminGuard } from '../admin/guards/admin.guard';
import { AdminNotificationsController } from './admin-notifications.controller';
import { CHANNEL_ADAPTERS } from './channels/channel-adapter.interface';
import { PushAdapter } from './channels/push.adapter';
import { DeviceTokenEntity } from './entities/device-token.entity';
import { NotificationChannelEntity } from './entities/notification-channel.entity';
import { NotificationDeliveryEntity } from './entities/notification-delivery.entity';
import { NotificationPreferenceEntity } from './entities/notification-preference.entity';
import { NotificationEntity } from './entities/notification.entity';
import { NotificationChannelsService } from './notification-channels.service';
import { NotificationDispatcherService } from './notification-dispatcher.service';
import { NotificationInboxService } from './notification-inbox.service';
import { NotificationSettingsController } from './notification-settings.controller';
import { NotificationSettingsService } from './notification-settings.service';
import { NotificationsController } from './notifications.controller';
import { NotificationsService } from './notifications.service';

/**
 * Cổng thông báo (spec 2026-10-23-cong-thong-bao-design). Chạy TRONG tiến trình API, chưa tách service.
 * Module này không import module nghiệp vụ nào — ngược lại, groups/expenses/settlements/friendships
 * import nó — nên không có vòng phụ thuộc.
 */
@Module({
  imports: [
    TypeOrmModule.forFeature([
      NotificationChannelEntity,
      DeviceTokenEntity,
      NotificationPreferenceEntity,
      NotificationEntity,
      NotificationDeliveryEntity
    ])
  ],
  controllers: [NotificationsController, NotificationSettingsController, AdminNotificationsController],
  providers: [
    NotificationsService,
    NotificationDispatcherService,
    NotificationInboxService,
    NotificationSettingsService,
    NotificationChannelsService,
    PushAdapter,
    AdminGuard,
    // Danh sách adapter đăng ký trong mã. Thêm kênh mới = thêm một adapter vào mảng này.
    { provide: CHANNEL_ADAPTERS, useFactory: (push: PushAdapter) => [push], inject: [PushAdapter] }
  ],
  exports: [NotificationsService]
})
export class NotificationsModule {}
