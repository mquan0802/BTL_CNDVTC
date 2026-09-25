import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type FriendRequestStatus = 'PENDING' | 'ACCEPTED' | 'REJECTED' | 'CANCELLED';

/**
 * Entity cho bảng `friend_requests`.
 * Schema gốc: migration 1757700004000-CreateFriendRequests.ts
 * Mô tả đầy đủ: schema.md Mục 4.4
 *
 * Không có cột hết hạn — lời mời PENDING tồn tại đến khi được chấp nhận,
 * từ chối, hoặc hủy (quyết định bỏ token mời, xem G2-1 trong kế hoạch đợt 2).
 */
@Entity('friend_requests')
export class FriendRequestEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'sender_id', type: 'uuid' })
  senderId: string;

  @Column({ name: 'receiver_id', type: 'uuid' })
  receiverId: string;

  @Column({ type: 'varchar', length: 20, default: 'PENDING' })
  status: FriendRequestStatus;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @Column({ name: 'responded_at', type: 'timestamptz', nullable: true })
  respondedAt: Date | null;
}
