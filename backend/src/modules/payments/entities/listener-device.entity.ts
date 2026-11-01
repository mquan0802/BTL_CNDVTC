import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Một máy được phép gửi sự kiện ngân hàng (spec cổng lắng nghe, Mục 2.2). Không lưu secret —
 * secret = HMAC(LISTENER_MASTER_KEY, id). Thu hồi = đặt `revokedAt`, không xoá dòng; lớp 0 đọc
 * cột này, và đó là cơ chế DUY NHẤT vô hiệu hoá được một secret đã suy ra (Mục 4.3).
 */
@Entity('listener_devices')
export class ListenerDeviceEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 100 })
  label: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @Column({ name: 'last_used_at', type: 'timestamptz', nullable: true })
  lastUsedAt: Date | null;

  @Column({ name: 'revoked_at', type: 'timestamptz', nullable: true })
  revokedAt: Date | null;
}
