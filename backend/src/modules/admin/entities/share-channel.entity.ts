import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

export const SHARE_CHANNEL_LAUNCH_TYPES = ['url_template', 'copy_then_open', 'system_share'] as const;
export type ShareChannelLaunchType = (typeof SHARE_CHANNEL_LAUNCH_TYPES)[number];

/**
 * Entity cho bảng `share_channels` (Mục 7.2, 7.10). Hành vi của kênh nằm trong
 * dữ liệu (`launchType` + `urlTemplate`) để thêm kênh không cần phát hành lại app.
 */
@Entity('share_channels')
export class ShareChannelEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 30, unique: true })
  key: string;

  @Column({ type: 'varchar', length: 100 })
  label: string;

  @Column({ name: 'icon_url', type: 'text', nullable: true })
  iconUrl: string | null;

  @Column({ name: 'launch_type', type: 'varchar', length: 30 })
  launchType: ShareChannelLaunchType;

  @Column({ name: 'url_template', type: 'text', nullable: true })
  urlTemplate: string | null;

  @Column({ type: 'boolean', default: true })
  enabled: boolean;

  @Column({ name: 'sort_order', type: 'int', default: 0 })
  sortOrder: number;
}
