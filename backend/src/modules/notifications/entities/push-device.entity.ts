import { Column, CreateDateColumn, Entity, Index, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

export type PushPlatform = 'ANDROID' | 'IOS' | 'WEB';

@Entity('push_devices')
@Index('UQ_push_devices_token', ['token'], { unique: true })
@Index('IDX_push_devices_user_id', ['userId'])
export class PushDeviceEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 1024 })
  token: string;

  @Column({ type: 'varchar', length: 10 })
  platform: PushPlatform;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
