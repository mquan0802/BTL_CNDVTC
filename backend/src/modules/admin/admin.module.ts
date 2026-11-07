import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AdminShareChannelsController } from './admin-share-channels.controller';
import { AdminAppSettingsController, AppSettingsController } from './app-settings.controller';
import { AppSettingsService } from './app-settings.service';
import { AppSettingsEntity } from './entities/app-settings.entity';
import { ShareChannelEntity } from './entities/share-channel.entity';
import { AdminGuard } from './guards/admin.guard';
import { ShareChannelsController } from './share-channels.controller';
import { ShareChannelsService } from './share-channels.service';

@Module({
  imports: [TypeOrmModule.forFeature([ShareChannelEntity, AppSettingsEntity])],
  controllers: [
    ShareChannelsController,
    AdminShareChannelsController,
    AppSettingsController,
    AdminAppSettingsController
  ],
  providers: [ShareChannelsService, AppSettingsService, AdminGuard]
})
export class AdminModule {}
