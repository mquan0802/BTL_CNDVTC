import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import type { CreateExpenseSplitDto } from '../../expenses/dto/expense.dto';

export type RecurringFrequency = 'DAILY' | 'WEEKLY' | 'MONTHLY' | 'YEARLY';
export type RecurringRuleKind = 'EXPENSE' | 'DEBT_REMINDER';

@Entity('recurring_rules')
export class RecurringRuleEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @Column({ type: 'varchar', length: 20, default: 'EXPENSE' })
  kind: RecurringRuleKind;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ name: 'category_id', type: 'uuid', nullable: true })
  categoryId: string | null;

  @Column({ type: 'varchar', length: 20 })
  frequency: RecurringFrequency;

  @Column({ type: 'decimal', precision: 20, scale: 0, nullable: true })
  amount: string | null;

  @Column({ name: 'default_split_type', type: 'varchar', length: 20, nullable: true })
  defaultSplitType: string | null;

  @Column({ name: 'default_split', type: 'jsonb', nullable: true })
  defaultSplit: CreateExpenseSplitDto | null;

  @Column({ name: 'payer_member_id', type: 'uuid', nullable: true })
  payerMemberId: string | null;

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

  /** Ngày kết thúc theo giờ VN (`YYYY-MM-DD`, có tính). Postgres trả cột `date` dạng chuỗi — so sánh chuỗi được. */
  @Column({ name: 'ends_on', type: 'date', nullable: true })
  endsOn: string | null;

  @Column({ name: 'paused_at', type: 'timestamptz', nullable: true })
  pausedAt: Date | null;

  @Column({ name: 'pause_reason', type: 'varchar', length: 200, nullable: true })
  pauseReason: string | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
