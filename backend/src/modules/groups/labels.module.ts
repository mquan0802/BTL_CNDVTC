import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { GroupsModule } from './groups.module';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { LabelsController } from './labels.controller';
import { LabelsService } from './labels.service';

@Module({
  imports: [TypeOrmModule.forFeature([GroupLabelEntity, GroupLabelMapEntity]), AuthModule, GroupsModule],
  controllers: [LabelsController],
  providers: [LabelsService]
})
export class LabelsModule {}
