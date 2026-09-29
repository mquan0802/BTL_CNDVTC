import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { LedgerModule } from '../../ledger/ledger.module';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupsModule } from '../groups.module';
import { OwnershipController } from './ownership.controller';
import { OwnershipService } from './ownership.service';

@Module({
  imports: [TypeOrmModule.forFeature([GroupMemberEntity]), GroupsModule, LedgerModule],
  controllers: [OwnershipController],
  providers: [OwnershipService]
})
export class OwnershipModule {}
