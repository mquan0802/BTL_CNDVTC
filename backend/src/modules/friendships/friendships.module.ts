import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BalancesModule } from '../balances/balances.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { PersonalDebtReminderEntity } from '../recurring/entities/personal-debt-reminder.entity';
import { UsersModule } from '../users/users.module';
import { FriendRequestEntity } from './entities/friend-request.entity';
import { FriendshipEntity } from './entities/friendship.entity';
import { FriendshipsController } from './friendships.controller';
import { FriendshipsService } from './friendships.service';
import { FriendDebtService } from './friend-debt.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from './interfaces/friend-notification-dispatcher.interface';
import { NotificationsFriendNotificationDispatcher } from './providers/notifications-friend-notification-dispatcher.provider';

@Module({
  imports: [
    TypeOrmModule.forFeature([FriendshipEntity, FriendRequestEntity, PersonalDebtReminderEntity]),
    UsersModule,
    NotificationsModule,
    BalancesModule
  ],
  controllers: [FriendshipsController],
  providers: [
    FriendshipsService,
    FriendDebtService,
    { provide: FRIEND_NOTIFICATION_DISPATCHER, useClass: NotificationsFriendNotificationDispatcher }
  ],
  exports: [FriendshipsService]
})
export class FriendshipsModule {}
