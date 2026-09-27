import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsModule } from '../groups.module';
import { OwnershipController } from './ownership.controller';
import { OwnershipService } from './ownership.service';

@Module({
  imports: [TypeOrmModule.forFeature([GroupMemberEntity]), GroupsModule],
  controllers: [OwnershipController],
  providers: [OwnershipService]
})
export class OwnershipModule {}
