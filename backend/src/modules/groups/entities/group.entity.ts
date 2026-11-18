import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

/** Entity for the `groups` table. */
@Entity('groups')
export class GroupEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 150 })
  name: string;

  @Column({ name: 'avatar_url', type: 'text', nullable: true })
  avatarUrl: string | null;

  @Column({ type: 'varchar', length: 20, default: 'ACTIVE' })
  status: 'ACTIVE' | 'ARCHIVED';

  @Column({ name: 'currency_code', type: 'varchar', length: 3, default: 'VND' })
  currencyCode: string;

  /** GROUP = nhóm thường; HIDDEN = nhóm ẩn của tab "Sổ nợ" (không có chủ nhóm, không hiện trong danh sách nhóm). */
  @Column({ type: 'varchar', length: 10, default: 'GROUP' })
  kind: 'GROUP' | 'HIDDEN';

  /** Chỉ nhóm ẩn: user_id các thành viên sắp tăng, nối dấu phẩy — khoá duy nhất của nhóm ẩn. */
  @Column({ name: 'member_key', type: 'text', nullable: true })
  memberKey: string | null;

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
