import { CreateDateColumn, Entity, PrimaryColumn } from 'typeorm';

/** Tài khoản nào được gắn vào thiết bị lắng nghe nào (spec cổng lắng nghe, Mục 12.2). */
@Entity('listener_device_users')
export class ListenerDeviceUserEntity {
  @PrimaryColumn({ name: 'device_id', type: 'uuid' })
  deviceId: string;

  @PrimaryColumn({ name: 'user_id', type: 'uuid' })
  userId: string;

  @CreateDateColumn({ name: 'linked_at', type: 'timestamptz' })
  linkedAt: Date;
}
