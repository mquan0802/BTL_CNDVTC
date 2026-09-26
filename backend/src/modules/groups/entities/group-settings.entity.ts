import { Column, Entity, PrimaryColumn, UpdateDateColumn } from 'typeorm';

/** Entity for the `group_settings` table — quan hệ 1-1 với `groups`. */
@Entity('group_settings')
export class GroupSettingsEntity {
  @PrimaryColumn({ name: 'group_id', type: 'uuid' })
  groupId: string;

  /** REQUIRED = trưởng nhóm duyệt yêu cầu, AUTO = tự động thêm vào — áp dụng chung cho deep link và QR. */
  @Column({ name: 'join_approval', type: 'varchar', length: 20, default: 'REQUIRED' })
  joinApproval: 'REQUIRED' | 'AUTO';

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
