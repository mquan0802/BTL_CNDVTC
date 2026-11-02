import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Entity cho bảng `payment_intents` (migration `CreatePaymentIntents1757700013000`).
 * Một settlement có thể có NHIỀU dòng theo thời gian (mã hết hạn hoặc bị người
 * dùng thu hồi để tạo mã mới), nhưng tối đa một dòng `revokedAt === null` tại
 * một thời điểm — ràng buộc bởi partial unique index `uq_payment_intents_active`
 * (migration `AddPaymentIntentRevocation1757700027000`). Xem `PaymentIntentsService.createOrGet`.
 */
@Entity('payment_intents')
export class PaymentIntentEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'settlement_id', type: 'uuid' })
  settlementId: string;

  @Column({ name: 'ref_code', type: 'varchar', length: 64 })
  refCode: string;

  @Column({ name: 'qr_payload', type: 'text' })
  qrPayload: string;

  @Column({ name: 'expires_at', type: 'timestamptz', nullable: true })
  expiresAt: Date | null;

  /** Thu hồi chủ động (hết hạn hoặc người dùng bấm "Tạo mã mới") — khác `expiresAt`
   * (hết hạn tự nhiên). `null` = còn hiệu lực. */
  @Column({ name: 'revoked_at', type: 'timestamptz', nullable: true })
  revokedAt: Date | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
