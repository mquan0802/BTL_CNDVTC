import { Column, Entity, JoinColumn, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import type { CreditShareScope } from '../credit-sharing.logic';
import { LenderEntity } from './lender.entity';

export type ConsentStatus = 'PENDING' | 'APPROVED' | 'DECLINED';

/**
 * Một yêu cầu xem hồ sơ và quyết định của người dùng (thiết kế mục 5.4). Trigger DB chỉ cho quyết định một lần,
 * sau đó chỉ cho đặt `revokedAt`.
 */
@Entity('credit_share_consents')
export class CreditShareConsentEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ name: 'lender_id', type: 'uuid' })
  lenderId: string;

  @ManyToOne(() => LenderEntity)
  @JoinColumn({ name: 'lender_id' })
  lender?: LenderEntity;

  @Column({ type: 'varchar', length: 30 })
  scope: CreditShareScope;

  /** Mục đích do đối tác ghi, lưu nguyên văn. */
  @Column({ type: 'varchar', length: 300 })
  purpose: string;

  @Column({ name: 'duration_days', type: 'smallint' })
  durationDays: number;

  @Column({ type: 'varchar', length: 20, default: 'PENDING' })
  status: ConsentStatus;

  @Column({ name: 'consent_text_version', type: 'varchar', length: 20, nullable: true })
  consentTextVersion: string | null;

  @Column({ name: 'decided_at', type: 'timestamptz', nullable: true })
  decidedAt: Date | null;

  @Column({ name: 'expires_at', type: 'timestamptz', nullable: true })
  expiresAt: Date | null;

  /** Lần quét mặt (`identity_verifications.id`) dùng để ký đồng ý. */
  @Column({ name: 'step_up_verification_id', type: 'uuid', nullable: true })
  stepUpVerificationId: string | null;

  @Column({ name: 'consent_hash', type: 'char', length: 64, nullable: true })
  consentHash: string | null;

  @Column({ name: 'revoked_at', type: 'timestamptz', nullable: true })
  revokedAt: Date | null;

  @Column({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
