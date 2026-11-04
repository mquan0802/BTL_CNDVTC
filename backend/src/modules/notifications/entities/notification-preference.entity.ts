import { Column, Entity, PrimaryColumn } from 'typeorm';

/** Bảng `notification_preferences` (spec Mục 6.3). Không có dòng = dùng mặc định của loại (bật). */
@Entity('notification_preferences')
export class NotificationPreferenceEntity {
  @PrimaryColumn({ name: 'user_id', type: 'uuid' })
  userId: string;

  @PrimaryColumn({ name: 'channel_key', type: 'varchar', length: 30 })
  channelKey: string;

  @PrimaryColumn({ type: 'varchar', length: 40 })
  type: string;

  @Column({ type: 'boolean' })
  enabled: boolean;
}
