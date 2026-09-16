import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

/**
 * Entity cho bảng `users`.
 * Schema gốc: migration 1757700001000-CreateUsers.ts
 * Mô tả đầy đủ: schema.md Mục 4.1
 */
@Entity('users')
export class UserEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 255, unique: true })
  email: string;

  @Column({ name: 'google_id', type: 'varchar', length: 255, unique: true, nullable: true })
  googleId: string | null;

  /** Chỉ tài khoản demo (Mục 7.1); null với Google users. */
  @Column({ name: 'password_hash', type: 'varchar', length: 255, nullable: true })
  passwordHash: string | null;

  @Column({ type: 'varchar', length: 100 })
  username: string;

  @Column({ name: 'avatar_url', type: 'text', nullable: true })
  avatarUrl: string | null;

  @Column({ type: 'varchar', length: 20, default: 'ACTIVE' })
  status: 'ACTIVE' | 'LOCKED';

  /** Tài khoản ngân hàng nhận tiền — sinh VietQR (Mục 9.2). */
  @Column({ name: 'bank_code', type: 'varchar', length: 20, nullable: true })
  bankCode: string | null;

  @Column({ name: 'bank_account_no', type: 'varchar', length: 50, nullable: true })
  bankAccountNo: string | null;

  @Column({ name: 'bank_account_name', type: 'varchar', length: 100, nullable: true })
  bankAccountName: string | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
