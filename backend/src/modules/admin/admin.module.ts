import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { UserEntity } from '../auth/entities/user.entity';
import { AdminUsersController } from './admin-users.controller';
import { AdminShareChannelsController } from './admin-share-channels.controller';
import { ShareChannelEntity } from './entities/share-channel.entity';
import { AdminGuard } from './guards/admin.guard';
import { ShareChannelsController } from './share-channels.controller';
import { ShareChannelsService } from './share-channels.service';

@Module({
  imports: [TypeOrmModule.forFeature([ShareChannelEntity, UserEntity]), AuthModule],
  controllers: [ShareChannelsController, AdminShareChannelsController, AdminUsersController],
  providers: [ShareChannelsService, AdminGuard]
})
export class AdminModule {}
