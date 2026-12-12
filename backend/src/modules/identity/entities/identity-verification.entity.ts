import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';
import type { StepUpPurpose } from '../identity.logic';

/**
 * Bảng `identity_verifications` — chỉ ghi thêm (trigger chặn UPDATE/DELETE/TRUNCATE).
 * Schema: migration 1757700066000-AddIdentityVerification.
 */
@Entity('identity_verifications')
export class IdentityVerificationEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  /** `STEP_UP`: quét mặt xác nhận trước thao tác nhạy cảm. `REVOKED`: người dùng tự huỷ xác minh, `result` luôn `PASSED`. */
  @Column({ type: 'varchar', length: 20 })
  kind: 'ONBOARDING' | 'STEP_UP' | 'REVOKED';

  /** Chỉ có ở `STEP_UP`. */
  @Column({ type: 'varchar', length: 30, nullable: true })
  purpose: StepUpPurpose | null;

  @Column({ type: 'varchar', length: 20 })
  result: 'PASSED' | 'REJECTED';

  @Column({ name: 'reject_reason', type: 'varchar', length: 50, nullable: true })
  rejectReason: string | null;

  @Column({ type: 'varchar', length: 30 })
  provider: string;

  @Column({ name: 'provider_ref', type: 'varchar', length: 100, nullable: true })
  providerRef: string | null;

  /** Phiên bản văn bản đồng ý xử lý dữ liệu sinh trắc mà người dùng đã thấy. */
  @Column({ name: 'consent_version', type: 'varchar', length: 20, nullable: true })
  consentVersion: string | null;

  @Column({ name: 'id_number_hmac', type: 'char', length: 64, nullable: true })
  idNumberHmac: string | null;

  /** numeric → chuỗi khi đọc từ Postgres. */
  @Column({ name: 'face_match_score', type: 'numeric', precision: 5, scale: 4, nullable: true })
  faceMatchScore: string | null;

  @Column({ name: 'liveness_score', type: 'numeric', precision: 5, scale: 4, nullable: true })
  livenessScore: string | null;

  @Column({ name: 'event_hash', type: 'char', length: 64 })
  eventHash: string;

  /** Service tự đặt (không để DB sinh) vì nó nằm trong `event_hash`. */
  @Column({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
