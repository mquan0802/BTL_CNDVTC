import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AdminShareChannelsController } from './admin-share-channels.controller';
import { ShareChannelEntity } from './entities/share-channel.entity';
import { AdminGuard } from './guards/admin.guard';
import { ShareChannelsController } from './share-channels.controller';
import { ShareChannelsService } from './share-channels.service';

@Module({
  imports: [TypeOrmModule.forFeature([ShareChannelEntity])],
  controllers: [ShareChannelsController, AdminShareChannelsController],
  providers: [ShareChannelsService, AdminGuard]
})
export class AdminModule {}
