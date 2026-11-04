import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { NotificationsModule } from '../notifications/notifications.module';
import { UsersModule } from '../users/users.module';
import { FriendRequestEntity } from './entities/friend-request.entity';
import { FriendshipEntity } from './entities/friendship.entity';
import { FriendshipsController } from './friendships.controller';
import { FriendshipsService } from './friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from './interfaces/friend-notification-dispatcher.interface';
import { NotificationsFriendNotificationDispatcher } from './providers/notifications-friend-notification-dispatcher.provider';

@Module({
  imports: [TypeOrmModule.forFeature([FriendshipEntity, FriendRequestEntity]), UsersModule, NotificationsModule],
  controllers: [FriendshipsController],
  providers: [
    FriendshipsService,
    { provide: FRIEND_NOTIFICATION_DISPATCHER, useClass: NotificationsFriendNotificationDispatcher }
  ],
  exports: [FriendshipsService]
})
export class FriendshipsModule {}
