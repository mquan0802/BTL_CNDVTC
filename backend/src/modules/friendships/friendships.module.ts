import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UsersModule } from '../users/users.module';
import { FriendRequestEntity } from './entities/friend-request.entity';
import { FriendshipEntity } from './entities/friendship.entity';
import { FriendshipsController } from './friendships.controller';
import { FriendshipsService } from './friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from './interfaces/friend-notification-dispatcher.interface';
import { NoopFriendNotificationDispatcher } from './providers/noop-friend-notification-dispatcher.provider';

@Module({
  imports: [TypeOrmModule.forFeature([FriendshipEntity, FriendRequestEntity]), UsersModule],
  controllers: [FriendshipsController],
  providers: [
    FriendshipsService,
    // TODO(G3-3): thay bằng cài đặt đẩy job hàng đợi thật khi worker thông báo xong.
    { provide: FRIEND_NOTIFICATION_DISPATCHER, useClass: NoopFriendNotificationDispatcher }
  ],
  exports: [FriendshipsService]
})
export class FriendshipsModule {}
