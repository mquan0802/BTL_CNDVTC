import { Column, CreateDateColumn, Entity, PrimaryColumn } from 'typeorm';

/**
 * Bảng `notifications` (spec Mục 6.4): sự kiện thông báo, đồng thời là hộp thư in-app.
 * `id` do ứng dụng sinh (không phải `@PrimaryGeneratedColumn`) để `INSERT` mảng xong là biết ngay
 * id mà không phải đọc lại — bước xếp hàng delivery cần chúng.
 */
@Entity('notifications')
export class NotificationEntity {
  @PrimaryColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 40 })
  type: string;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ type: 'text' })
  body: string;

  /** Tham số deep link: groupId, settlementId, expenseId… Giá trị phải là chuỗi (ràng buộc của FCM `data`). */
  @Column({ type: 'jsonb', default: () => `'{}'::jsonb` })
  data: Record<string, string>;

  @Column({ name: 'expires_at', type: 'timestamptz' })
  expiresAt: Date;

  @Column({ name: 'read_at', type: 'timestamptz', nullable: true })
  readAt: Date | null;

  /** timestamptz(3): xem ghi chú ở migration CreateNotifications — cursor đi qua Date của JS. */
  @CreateDateColumn({ name: 'created_at', type: 'timestamptz', precision: 3 })
  createdAt: Date;
}
