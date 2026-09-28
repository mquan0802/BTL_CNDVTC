import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type GroupInviteType = 'LINK' | 'QR';

/**
 * Entity cho bảng `group_invites`.
 * Schema gốc: migration 1757700020000-CreateGroupInvites.ts · Mô tả: schema.md Mục 4.19
 */
@Entity('group_invites')
export class GroupInviteEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ type: 'varchar', length: 10 })
  type: GroupInviteType;

  @Column({ type: 'varchar', length: 64, unique: true })
  token: string;

  @Column({ name: 'expires_at', type: 'timestamptz', nullable: true })
  expiresAt: Date | null;

  @Column({ name: 'revoked_at', type: 'timestamptz', nullable: true })
  revokedAt: Date | null;

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
