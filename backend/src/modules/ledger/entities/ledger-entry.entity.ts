import { CreateDateColumn, Column, Entity, PrimaryGeneratedColumn } from 'typeorm';
import { LedgerEntryType } from '../enums/ledger-entry-type.enum';

/**
 * Bảng `ledger_entries` — bất biến hoàn toàn (QT-10).
 * Chỉ cho phép INSERT. Không có endpoint PATCH hay DELETE.
 *
 * Cột khớp đúng migration 1757700016000-CreateLedgerEntries: cố ý không có
 * khóa ngoại vì `targetId` đa hình (trỏ tới expenses/settlements/group_members
 * tùy `targetType`).
 */
@Entity('ledger_entries')
export class LedgerEntryEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  /** Người thực hiện hành động tạo ra bản ghi này. */
  @Column({ name: 'actor_user_id', type: 'uuid' })
  actorUserId: string;

  @Column({ type: 'varchar', length: 50 })
  action: LedgerEntryType;

  @Column({ name: 'target_type', type: 'varchar', length: 50 })
  targetType: string;

  @Column({ name: 'target_id', type: 'uuid' })
  targetId: string;

  /** Ảnh chụp dữ liệu trước khi thay đổi. Null nếu là bản ghi tạo mới. */
  @Column({ name: 'before_data', type: 'jsonb', nullable: true })
  beforeData: Record<string, unknown> | null;

  /** Ảnh chụp dữ liệu sau khi thay đổi. */
  @Column({ name: 'after_data', type: 'jsonb', nullable: true })
  afterData: Record<string, unknown> | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
