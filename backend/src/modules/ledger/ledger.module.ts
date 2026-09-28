import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module';
import { GroupsModule } from '../groups/groups.module';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { LedgerController } from './ledger.controller';
import { LedgerService } from './ledger.service';
import { LedgerSubscriber } from './ledger.subscriber';

/**
 * Module nhật ký nhóm (G1-7).
 *
 * - Export LedgerService để các module khác (expenses, settlements…)
 *   có thể ghi bản ghi vào nhật ký qua LedgerService.append().
 * - LedgerSubscriber tự động hook vào TypeORM DataSource để ghi nhật ký
 *   khi có biến động thành viên/nhóm mà không cần sửa groups/ (G1-7.2).
 */
@Module({
  imports: [TypeOrmModule.forFeature([LedgerEntryEntity]), AuthModule, GroupsModule],
  controllers: [LedgerController],
  providers: [LedgerService, LedgerSubscriber],
  exports: [LedgerService]
})
export class LedgerModule {}
