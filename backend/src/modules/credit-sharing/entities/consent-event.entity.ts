import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type ConsentEventType = 'REQUESTED' | 'APPROVED' | 'DECLINED' | 'REVOKED' | 'ACCESSED';

/** Nhật ký chỉ ghi thêm của một đồng ý chia sẻ, gồm cả mỗi lần đối tác đọc hồ sơ. */
@Entity('consent_events')
export class ConsentEventEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'consent_id', type: 'uuid' })
  consentId: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ name: 'lender_id', type: 'uuid' })
  lenderId: string;

  @Column({ type: 'varchar', length: 20 })
  type: ConsentEventType;

  /** Hash neo lên blockchain, không chứa dữ liệu cá nhân dạng rõ. */
  @Column({ name: 'event_hash', type: 'char', length: 64 })
  eventHash: string;

  @Column({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
