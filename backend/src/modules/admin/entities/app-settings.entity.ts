import { Column, Entity, PrimaryColumn } from 'typeorm';

/** Bảng một dòng `app_settings` (`CHECK id = 1`): cấu hình chung admin sửa được — tên, logo, màu chủ đạo. */
@Entity('app_settings')
export class AppSettingsEntity {
  @PrimaryColumn({ type: 'smallint' })
  id: number;

  @Column({ name: 'app_name', type: 'varchar', length: 50 })
  appName: string;

  @Column({ name: 'logo_url', type: 'text', nullable: true })
  logoUrl: string | null;

  @Column({ name: 'primary_color', type: 'varchar', length: 7 })
  primaryColor: string;

  @Column({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
