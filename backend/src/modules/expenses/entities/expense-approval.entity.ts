import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import type { ApprovalDecision } from '../approval-rules';

/** Một người cần đồng thuận một khoản chi (ĐT-01). */
@Entity('expense_approvals')
export class ExpenseApprovalEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'expense_id', type: 'uuid' })
  expenseId: string;

  @Column({ name: 'group_member_id', type: 'uuid' })
  groupMemberId: string;

  @Column({ type: 'varchar', length: 10, default: 'PENDING' })
  decision: ApprovalDecision;

  @Column({ type: 'varchar', length: 500, nullable: true })
  reason: string | null;

  @Column({ name: 'decided_at', type: 'timestamptz', nullable: true })
  decidedAt: Date | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
