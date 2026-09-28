import { DataSource, EntitySubscriberInterface, EventSubscriber, InsertEvent, UpdateEvent } from 'typeorm';
import { Injectable } from '@nestjs/common';
import { InjectDataSource } from '@nestjs/typeorm';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { LedgerService } from './ledger.service';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';

/**
 * TypeORM Subscriber — tự động ghi nhật ký khi có biến động thành viên hoặc nhóm (G1-7.2).
 *
 * Các sự kiện được theo dõi:
 *  - afterInsert(GroupMemberEntity) với role=MEMBER  → MEMBER_ADDED
 *  - afterInsert(GroupEntity)                        → GROUP_CREATED
 *  - afterUpdate(GroupMemberEntity) leftAt set        → MEMBER_REMOVED
 *  - afterUpdate(GroupEntity) status=ARCHIVED         → GROUP_ARCHIVED
 *  - afterUpdate(GroupEntity) status=ACTIVE           → GROUP_UNARCHIVED
 *
 * Không chạm vào groups/ — không vi phạm ràng buộc không sửa main.
 */
@Injectable()
@EventSubscriber()
export class LedgerSubscriber implements EntitySubscriberInterface {
  constructor(
    @InjectDataSource() private readonly dataSource: DataSource,
    private readonly ledgerService: LedgerService
  ) {
    // Tự đăng ký vào DataSource để TypeORM nhận events.
    this.dataSource.subscribers.push(this);
  }

  // ── INSERT ────────────────────────────────────────────────────────────────

  afterInsert = (event: InsertEvent<unknown>): void => {
    const entity = event.entity;

    if (entity instanceof GroupMemberEntity) {
      // Chủ nhóm được tạo cùng lúc với nhóm → bỏ qua (GROUP_CREATED đã bao gồm)
      if (entity.role === 'OWNER') return;

      void this.ledgerService.append({
        groupId: entity.groupId,
        actorId: entity.userId,
        type: LedgerEntryType.MEMBER_ADDED,
        meta: { memberId: entity.id, userId: entity.userId }
      });
      return;
    }

    if (entity instanceof GroupEntity) {
      void this.ledgerService.append({
        groupId: entity.id,
        actorId: entity.createdBy,
        type: LedgerEntryType.GROUP_CREATED,
        meta: { name: entity.name }
      });
    }
  };

  // ── UPDATE ────────────────────────────────────────────────────────────────

  afterUpdate = (event: UpdateEvent<unknown>): void => {
    const entity = event.entity;
    if (!entity) return;

    if (entity instanceof GroupMemberEntity && entity.leftAt !== null) {
      // leftAt được set → thành viên rời/bị xóa khỏi nhóm
      void this.ledgerService.append({
        groupId: entity.groupId,
        actorId: entity.userId,
        type: LedgerEntryType.MEMBER_REMOVED,
        meta: { memberId: entity.id, userId: entity.userId }
      });
      return;
    }

    if (entity instanceof GroupEntity) {
      const type = entity.status === 'ARCHIVED' ? LedgerEntryType.GROUP_ARCHIVED : LedgerEntryType.GROUP_UNARCHIVED;

      void this.ledgerService.append({
        groupId: entity.id,
        actorId: entity.createdBy,
        type,
        meta: { status: entity.status }
      });
    }
  };
}
