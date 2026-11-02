import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from 'src/modules/auth/auth.module';
import { PushDeviceEntity } from './entities/push-device.entity';
import { PushNotificationsService } from './push-notifications.service';
import { PushTokensController } from './push-tokens.controller';

@Module({
  imports: [TypeOrmModule.forFeature([PushDeviceEntity]), AuthModule],
  controllers: [PushTokensController],
  providers: [PushNotificationsService],
  exports: [PushNotificationsService]
})
export class NotificationsModule {}
