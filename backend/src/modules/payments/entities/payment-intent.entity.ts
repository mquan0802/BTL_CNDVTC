import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Entity cho bảng `payment_intents` (migration `CreatePaymentIntents1757700013000`,
 * đã có sẵn từ trước, chưa dùng tới). Quan hệ 1-1 với `settlements` qua UNIQUE
 * trên `settlement_id` — một thanh toán chỉ có đúng một mã QR, gọi lại thì trả
 * về chính intent đã tạo (xem `PaymentIntentsService.createOrGet`).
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

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
