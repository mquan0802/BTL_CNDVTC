import { forwardRef, Module } from '@nestjs/common';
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
 * - Export LedgerService để các module khác (groups, expenses, settlements…)
 *   ghi bản ghi vào nhật ký qua LedgerService.appendSafe().
 * - LedgerSubscriber tự động hook vào TypeORM DataSource, chỉ còn xử lý
 *   GROUP_CREATED (xem docstring của subscriber) — các sự kiện groups còn
 *   lại gọi tường minh từ groups.module.ts, nên import GroupsModule ở đây
 *   và bị GroupsModule import ngược lại là vòng lặp thật sự, phá bằng
 *   forwardRef ở cả hai phía.
 */
@Module({
  imports: [TypeOrmModule.forFeature([LedgerEntryEntity]), AuthModule, forwardRef(() => GroupsModule)],
  controllers: [LedgerController],
  providers: [LedgerService, LedgerSubscriber],
  exports: [LedgerService]
})
export class LedgerModule {}
