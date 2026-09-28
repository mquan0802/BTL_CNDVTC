import { DataSource, EntitySubscriberInterface, EventSubscriber, InsertEvent, UpdateEvent } from 'typeorm';
import { Injectable, Logger } from '@nestjs/common';
import { InjectDataSource } from '@nestjs/typeorm';
import { GroupMemberRole } from '../groups/constants/group-member-role.constant';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { LedgerTargetType } from './constants/ledger-target-type.constant';
import { LedgerService } from './ledger.service';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';
import { AppendLedgerEntry } from './interfaces/append-ledger-entry.interface';

/**
 * TypeORM Subscriber — tự động ghi nhật ký khi có biến động thành viên hoặc nhóm (G1-7.2).
 *
 * Các sự kiện được theo dõi:
 *  - afterInsert(GroupMemberEntity) với role=MEMBER  → MEMBER_ADDED
 *  - afterInsert(GroupEntity)                        → GROUP_CREATED
 *  - afterUpdate(GroupMemberEntity) leftAt: null→set  → MEMBER_REMOVED
 *  - afterUpdate(GroupEntity) status: ACTIVE→ARCHIVED  → GROUP_ARCHIVED
 *  - afterUpdate(GroupEntity) status: ARCHIVED→ACTIVE  → GROUP_UNARCHIVED
 *
 * Dùng `event.databaseEntity` (giá trị trước khi update, TypeORM chỉ nạp khi
 * entity được load rồi save lại — đúng cách mọi service trong module groups
 * đang làm) để chỉ ghi log ở đúng lần chuyển trạng thái, không ghi lại ở mọi
 * lần save không liên quan (đổi tên nhóm, sửa avatar...).
 *
 * Không chạm vào groups/ — không vi phạm ràng buộc không sửa main.
 */
@Injectable()
@EventSubscriber()
export class LedgerSubscriber implements EntitySubscriberInterface {
  private readonly logger = new Logger(LedgerSubscriber.name);

  constructor(
    @InjectDataSource() private readonly dataSource: DataSource,
    private readonly ledgerService: LedgerService
  ) {
    // Tự đăng ký vào DataSource để TypeORM nhận events.
    this.dataSource.subscribers.push(this);
  }

  private append(payload: AppendLedgerEntry): void {
    this.ledgerService.append(payload).catch((error: unknown) => {
      this.logger.error(`Ghi nhật ký thất bại (action=${payload.action}, groupId=${payload.groupId})`, error);
    });
  }

  // ── INSERT ────────────────────────────────────────────────────────────────

  afterInsert = (event: InsertEvent<unknown>): void => {
    const entity = event.entity;

    if (entity instanceof GroupMemberEntity) {
      // Chủ nhóm được tạo cùng lúc với nhóm → bỏ qua (GROUP_CREATED đã bao gồm)
      if (entity.role === GroupMemberRole.OWNER) return;

      this.append({
        groupId: entity.groupId,
        actorUserId: entity.userId,
        action: LedgerEntryType.MEMBER_ADDED,
        targetType: LedgerTargetType.GROUP_MEMBER,
        targetId: entity.id,
        afterData: { memberId: entity.id, userId: entity.userId }
      });
      return;
    }

    if (entity instanceof GroupEntity) {
      this.append({
        groupId: entity.id,
        actorUserId: entity.createdBy,
        action: LedgerEntryType.GROUP_CREATED,
        targetType: LedgerTargetType.GROUP,
        targetId: entity.id,
        afterData: { name: entity.name }
      });
    }
  };

  // ── UPDATE ────────────────────────────────────────────────────────────────

  afterUpdate = (event: UpdateEvent<unknown>): void => {
    const entity = event.entity;
    if (!entity) return;

    if (entity instanceof GroupMemberEntity) {
      const previousLeftAt = (event.databaseEntity as GroupMemberEntity | undefined)?.leftAt ?? null;

      // Chỉ ghi log ở đúng lần chuyển null → set, không ghi lại nếu đã rời từ trước
      if (previousLeftAt === null && entity.leftAt !== null) {
        this.append({
          groupId: entity.groupId,
          actorUserId: entity.userId,
          action: LedgerEntryType.MEMBER_REMOVED,
          targetType: LedgerTargetType.GROUP_MEMBER,
          targetId: entity.id,
          beforeData: { leftAt: null },
          afterData: { leftAt: entity.leftAt }
        });
      }
      return;
    }

    if (entity instanceof GroupEntity) {
      const previousStatus = (event.databaseEntity as GroupEntity | undefined)?.status;

      // Bỏ qua nếu status không đổi (ví dụ chỉ đổi tên/avatar)
      if (previousStatus === undefined || previousStatus === entity.status) return;

      const action = entity.status === 'ARCHIVED' ? LedgerEntryType.GROUP_ARCHIVED : LedgerEntryType.GROUP_UNARCHIVED;

      this.append({
        groupId: entity.id,
        actorUserId: entity.createdBy,
        action,
        targetType: LedgerTargetType.GROUP,
        targetId: entity.id,
        beforeData: { status: previousStatus },
        afterData: { status: entity.status }
      });
    }
  };
}
