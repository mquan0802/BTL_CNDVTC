import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';
import { BankEventFailure } from '../constants/bank-event.constant';

/** `rawText` bị xoá khỏi payload sau 48 giờ khi đã xử lý, hoặc sau 30 ngày bất kể (QĐ-L). */
export interface BankEventPayload {
  pkg: string;
  rawText?: string;
  postedAt: number;
  deviceId: string;
}

/**
 * Nhật ký thô mọi sự kiện ngân hàng nhận vào, kể cả bị từ chối (migration
 * `CreateWebhookEvents1757700014000` + `ExtendWebhookEvents1757700043000`). Giữ tên bảng cũ dù
 * endpoint đã đổi tên (Mục 2.4). `idempotencyKey` NULL = dòng bằng chứng bị từ chối ở lớp 0–2.
 */
@Entity('webhook_events')
export class WebhookEventEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'idempotency_key', type: 'varchar', length: 128, nullable: true })
  idempotencyKey: string | null;

  @Column({ name: 'ref_code', type: 'varchar', length: 64 })
  refCode: string;

  @Column({ name: 'raw_payload', type: 'jsonb' })
  rawPayload: BankEventPayload;

  @Column({ type: 'varchar', length: 255 })
  signature: string;

  @CreateDateColumn({ name: 'received_at', type: 'timestamptz' })
  receivedAt: Date;

  @Column({ name: 'processed_at', type: 'timestamptz', nullable: true })
  processedAt: Date | null;

  @Column({ name: 'failure_reason', type: 'varchar', length: 40, nullable: true })
  failureReason: BankEventFailure | null;
}
