import { Module } from '@nestjs/common';
import { AuthModule } from 'src/modules/auth/auth.module';
import { GroupsModule } from 'src/modules/groups/groups.module';
import { SyncController } from './sync.controller';
import { SyncService } from './sync.service';

@Module({
  imports: [AuthModule, GroupsModule],
  controllers: [SyncController],
  providers: [SyncService]
})
export class SyncModule {}
