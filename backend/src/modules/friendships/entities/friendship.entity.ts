import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Entity cho bảng `friendships`.
 * Schema gốc: migration 1757700003000-CreateFriendships.ts
 * Mô tả đầy đủ: schema.md Mục 4.3
 *
 * Cặp đã được chuẩn hóa `userLowId < userHighId` ở tầng service trước khi
 * ghi, để một quan hệ A-B chỉ tồn tại đúng một dòng.
 */
@Entity('friendships')
export class FriendshipEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_low_id', type: 'uuid' })
  userLowId: string;

  @Column({ name: 'user_high_id', type: 'uuid' })
  userHighId: string;

  @Column({ name: 'friend_date', type: 'timestamptz' })
  friendDate: Date;
}
