import { Column, Entity, JoinColumn, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { ExpenseEntity } from './expense.entity';

@Entity('expense_shares')
export class ExpenseShareEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'expense_id', type: 'uuid' })
  expenseId: string;

  @Column({ name: 'group_member_id', type: 'uuid' })
  groupMemberId: string;

  @Column({ type: 'decimal', precision: 20, scale: 0 })
  amount: string;

  @ManyToOne(() => ExpenseEntity, (expense) => expense.shares, { onDelete: 'RESTRICT' })
  @JoinColumn({ name: 'expense_id' })
  expense: ExpenseEntity;
}
