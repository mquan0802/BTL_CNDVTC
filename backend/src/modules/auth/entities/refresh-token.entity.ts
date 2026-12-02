import { Column, Entity, JoinColumn, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { UserEntity } from './user.entity';

/**
 * Entity cho bảng `refresh_tokens`.
 * Schema gốc: migration 1757700002000-CreateRefreshTokens.ts
 * Mô tả đầy đủ: schema.md Mục 4.2
 *
 * Xoay vòng (rotation) và thu hồi (QT-14) qua cột `revoked_at`:
 * - NULL = token còn hiệu lực
 * - non-NULL = đã bị rotation thay thế (còn đổi được trong 60 giây ân hạn, xem AuthService.refresh)
 * Đăng xuất / khoá tài khoản XOÁ dòng chứ không đặt revoked_at.
 */
@Entity('refresh_tokens')
export class RefreshTokenEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @ManyToOne(() => UserEntity, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'user_id' })
  user: UserEntity;

  /** SHA-256 hash của refresh token thô — không lưu token gốc xuống DB. */
  @Column({ name: 'token_hash', type: 'varchar', unique: true })
  tokenHash: string;

  @Column({ name: 'expires_at', type: 'timestamptz' })
  expiresAt: Date;

  /** Null = còn hiệu lực. Non-null = đã thu hồi. */
  @Column({ name: 'revoked_at', type: 'timestamptz', nullable: true })
  revokedAt: Date | null;

  @Column({ name: 'created_at', type: 'timestamptz', default: () => 'now()' })
  createdAt: Date;
}
