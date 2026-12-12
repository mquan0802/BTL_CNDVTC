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

  /** eKYC EK-01 — migration 1757700066000-AddIdentityVerification. */
  @Column({ name: 'kyc_status', type: 'varchar', length: 20, default: 'UNVERIFIED' })
  kycStatus: 'UNVERIFIED' | 'VERIFIED';

  /** Họ tên theo CCCD (khác `username` tự đặt) — EK-02 đối chiếu tên chủ tài khoản ngân hàng với cột này. */
  @Column({ name: 'legal_name', type: 'varchar', length: 100, nullable: true })
  legalName: string | null;

  @Column({ name: 'kyc_verified_at', type: 'timestamptz', nullable: true })
  kycVerifiedAt: Date | null;

  /** HMAC số CCCD — không bao giờ lưu số rõ. */
  @Column({ name: 'kyc_id_hmac', type: 'char', length: 64, nullable: true, select: false })
  kycIdHmac: string | null;

  /** Ảnh chân dung tham chiếu đã mã hoá. `select: false`: vài trăm KB, không kéo theo mọi lần đọc user. */
  @Column({ name: 'face_reference_enc', type: 'bytea', nullable: true, select: false })
  faceReferenceEnc: Buffer | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
