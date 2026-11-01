import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type SettlementStatus = 'PENDING' | 'AWAITING_CONFIRMATION' | 'COMPLETED' | 'REJECTED' | 'CANCELLED';
export type SettlementPaymentMethod = 'MANUAL' | 'GATEWAY';

/**
 * Entity tạm cho module balances truy vấn dữ liệu thanh toán đã hoàn tất.
 * Module G1-6 (Settlements) sẽ sở hữu entity đầy đủ. G1-5 chỉ đọc các cột tối
 * thiểu cần thiết để tính toán số dư (QT-02, Mục 6.1).
 */
@Entity('settlements')
export class SettlementBalanceViewEntity {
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

  /** QĐ-G: số thực nhận nếu ngân hàng đã báo — thắng `amount` khi tính số dư. */
  @Column({ name: 'actual_amount', type: 'decimal', precision: 20, scale: 0, nullable: true })
  actualAmount: string | null;

  @Column({ type: 'varchar', length: 20 })
  status: SettlementStatus;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
