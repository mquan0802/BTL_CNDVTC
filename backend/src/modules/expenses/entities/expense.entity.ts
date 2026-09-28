import { Column, CreateDateColumn, Entity, OneToMany, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';
import { ExpenseShareEntity } from './expense-share.entity';

export type ExpenseStatus = 'ACTIVE' | 'LOCKED' | 'DELETED';
export type SplitType = 'EQUAL' | 'EXACT' | 'PERCENTAGE' | 'SHARE';

@Entity('expenses')
export class ExpenseEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ type: 'text', nullable: true })
  description: string | null;

  @Column({ name: 'category_id', type: 'uuid', nullable: true })
  categoryId: string | null;

  @Column({ name: 'paid_by_member_id', type: 'uuid' })
  paidByMemberId: string;

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @Column({ type: 'decimal', precision: 20, scale: 0 })
  amount: string;

  @Column({ name: 'split_type', type: 'varchar', length: 20 })
  splitType: SplitType;

  @Column({ name: 'receipt_url', type: 'text', nullable: true })
  receiptUrl: string | null;

  @Column({ type: 'varchar', length: 20, default: 'ACTIVE' })
  status: ExpenseStatus;

  @Column({ type: 'integer', default: 1 })
  version: number;

  @Column({ name: 'adjusts_expense_id', type: 'uuid', nullable: true })
  adjustsExpenseId: string | null;

  @Column({ name: 'adjustment_reason', type: 'text', nullable: true })
  adjustmentReason: string | null;

  @Column({ name: 'spent_at', type: 'timestamptz' })
  spentAt: Date;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;

  @OneToMany(() => ExpenseShareEntity, (share) => share.expense, { cascade: true })
  shares: ExpenseShareEntity[];
}
