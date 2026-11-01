import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import type { SettlementStatus } from '../settlement-rules';

export type SettlementPaymentMethod = 'MANUAL' | 'GATEWAY';

/**
 * Entity đầy đủ của bảng `settlements` (G1-6). Tồn tại song song với
 * `SettlementBalanceViewEntity` của module balances (chỉ đọc, cùng bảng) — an toàn
 * vì schema đi bằng migration, không dùng synchronize. Gộp hai entity là việc dọn dẹp về sau.
 */
@Entity('settlements')
export class SettlementEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ name: 'payer_member_id', type: 'uuid' })
  payerMemberId: string;

  @Column({ name: 'payee_member_id', type: 'uuid' })
  payeeMemberId: string;

  @Column({ type: 'decimal', precision: 20, scale: 0 })
  amount: string;

  /**
   * Số thực nhận do ngân hàng báo về (QĐ-G, spec cổng lắng nghe Mục 4.6). NULL với thanh toán
   * thủ công. Chỉ ghi đúng một lần, lúc chuyển sang COMPLETED. Số dư dùng `actualAmount ?? amount`.
   */
  @Column({ name: 'actual_amount', type: 'decimal', precision: 20, scale: 0, nullable: true })
  actualAmount: string | null;

  @Column({ name: 'payment_method', type: 'varchar', length: 20 })
  paymentMethod: SettlementPaymentMethod;

  @Column({ type: 'varchar', length: 20, default: 'PENDING' })
  status: SettlementStatus;

  @Column({ name: 'created_by_member_id', type: 'uuid' })
  createdByMemberId: string;

  @Column({ name: 'confirmed_at', type: 'timestamptz', nullable: true })
  confirmedAt: Date | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
