import { DataSource, EntitySubscriberInterface, EventSubscriber, InsertEvent } from 'typeorm';
import { Injectable } from '@nestjs/common';
import { InjectDataSource } from '@nestjs/typeorm';
import { GroupEntity } from '../groups/entities/group.entity';
import { LedgerTargetType } from './constants/ledger-target-type.constant';
import { LedgerService } from './ledger.service';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';

/**
 * TypeORM Subscriber — tự động ghi nhật ký khi tạo nhóm mới (G1-7.2).
 *
 * Chỉ còn xử lý GROUP_CREATED — sự kiện duy nhất mà actor luôn suy được
 * chính xác 100% từ bản thân entity (`entity.createdBy`), không phụ thuộc
 * ai gọi API.
 *
 * MEMBER_ADDED, MEMBER_REMOVED, GROUP_ARCHIVED, GROUP_UNARCHIVED đã CHUYỂN
 * SANG gọi `ledgerService.appendAfterCommit()` tường minh ngay tại groups.service.ts/
 * ownership.service.ts. Lý do: entity được lưu xuống DB chỉ mang danh tính
 * *đối tượng bị tác động* (thành viên được thêm/xóa, nhóm bị đổi trạng thái),
 * không mang danh tính *người gọi API* — khi hai bên khác nhau (trưởng nhóm
 * thêm/xóa người khác, trưởng nhóm mới archive sau khi đã nhận chuyển quyền),
 * subscriber ghi nhầm actor thành đối tượng bị tác động. Chỉ tầng
 * controller/service mới có danh tính người gọi thật, nên 4 sự kiện đó phải
 * ghi tường minh tại đó.
 *
 * Không chạm vào groups/ cho GROUP_CREATED — không vi phạm ràng buộc không
 * sửa main cho phần còn tự động được.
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

  afterInsert = (event: InsertEvent<unknown>): void => {
    const entity = event.entity;

    if (entity instanceof GroupEntity) {
      this.ledgerService.appendAfterCommit({
        groupId: entity.id,
        actorUserId: entity.createdBy,
        action: LedgerEntryType.GROUP_CREATED,
        targetType: LedgerTargetType.GROUP,
        targetId: entity.id,
        afterData: { name: entity.name }
      });
    }
  };
}
