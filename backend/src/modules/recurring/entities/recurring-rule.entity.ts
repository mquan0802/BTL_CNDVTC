import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import { CreateExpenseSplitDto } from 'src/modules/expenses/dto/expense.dto';

export type RecurringFrequency = 'DAILY' | 'WEEKLY' | 'MONTHLY' | 'YEARLY';

@Entity('recurring_rules')
export class RecurringRuleEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ name: 'category_id', type: 'uuid', nullable: true })
  categoryId: string | null;

  @Column({ type: 'varchar', length: 20 })
  frequency: RecurringFrequency;

  @Column({ type: 'decimal', precision: 20, scale: 0, nullable: true })
  amount: string | null;

  @Column({ name: 'default_split_type', type: 'varchar', length: 20 })
  defaultSplitType: string;

  @Column({ name: 'default_split', type: 'jsonb', nullable: true })
  defaultSplit: CreateExpenseSplitDto | null;

  @Column({ name: 'payer_member_id', type: 'uuid' })
  payerMemberId: string;

  @Column({ name: 'requires_confirmation', type: 'boolean', default: true })
  requiresConfirmation: boolean;

  @Column({ name: 'is_active', type: 'boolean', default: true })
  isActive: boolean;

  @Column({ name: 'next_run_at', type: 'timestamptz' })
  nextRunAt: Date;

  @Column({ name: 'schedule_day', type: 'smallint' })
  scheduleDay: number;

  @Column({ name: 'schedule_month', type: 'smallint' })
  scheduleMonth: number;

  @Column({ name: 'last_run_at', type: 'timestamptz', nullable: true })
  lastRunAt: Date | null;

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
