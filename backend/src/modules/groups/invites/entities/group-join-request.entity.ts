import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type JoinRequestStatus = 'PENDING' | 'APPROVED' | 'REJECTED';

/**
 * Entity cho bảng `group_join_requests`.
 * Schema gốc: migration 1757700021000-CreateGroupJoinRequests.ts · Mô tả: schema.md Mục 4.20
 */
@Entity('group_join_requests')
export class GroupJoinRequestEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 20, default: 'PENDING' })
  status: JoinRequestStatus;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @Column({ name: 'responded_at', type: 'timestamptz', nullable: true })
  respondedAt: Date | null;

  /** `null` khi chưa xử lý, hoặc khi tự duyệt do người gửi đã vào nhóm bằng mã QR. */
  @Column({ name: 'responded_by', type: 'uuid', nullable: true })
  respondedBy: string | null;
}
