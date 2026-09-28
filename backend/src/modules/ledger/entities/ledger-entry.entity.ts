import { CreateDateColumn, Column, Entity, PrimaryGeneratedColumn } from 'typeorm';
import { LedgerEntryType } from '../enums/ledger-entry-type.enum';

/**
 * Bảng `ledger_entries` — bất biến hoàn toàn (QT-10).
 * Chỉ cho phép INSERT. Không có endpoint PATCH hay DELETE.
 */
@Entity('ledger_entries')
export class LedgerEntryEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  /** Người thực hiện hành động tạo ra bản ghi này. */
  @Column({ name: 'actor_id', type: 'uuid' })
  actorId: string;

  @Column({ type: 'varchar', length: 60 })
  type: LedgerEntryType;

  /** Dữ liệu bổ sung tuỳ loại sự kiện. Null nếu không cần. */
  @Column({ type: 'jsonb', nullable: true })
  meta: Record<string, unknown> | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
