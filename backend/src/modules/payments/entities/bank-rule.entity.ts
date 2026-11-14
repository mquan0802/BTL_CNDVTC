import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

export const BANK_RULE_CHANNELS = ['PUSH', 'SMS', 'EMAIL'] as const;
export type BankRuleChannel = (typeof BANK_RULE_CHANNELS)[number];

/**
 * Cấu hình một kênh thông báo của một ngân hàng (spec cổng lắng nghe, Mục 2.1). Khuôn giống
 * `share_channels`: `code` bất biến sau khi tạo, không có thao tác xoá. Regex chỉ server đọc;
 * điện thoại chỉ nhận `code/label/channel/packageName` (Mục 2.1.1).
 */
@Entity('bank_rules')
export class BankRuleEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 20, unique: true })
  code: string;

  @Column({ type: 'varchar', length: 100 })
  label: string;

  /** Mã VietQR (`VIETQR_BANKS.code`) — chỉ ngân hàng có dòng đang bật mới hiện ở bộ chọn tài khoản nhận tiền. */
  @Column({ name: 'bank_code', type: 'varchar', length: 20, nullable: true })
  bankCode: string | null;

  @Column({ type: 'varchar', length: 10 })
  channel: BankRuleChannel;

  @Column({ name: 'package_name', type: 'varchar', length: 100 })
  packageName: string;

  @Column({ name: 'credit_amount_pattern', type: 'text' })
  creditAmountPattern: string;

  @Column({ name: 'debit_amount_pattern', type: 'text', nullable: true })
  debitAmountPattern: string | null;

  /** Thông báo tiền vào THẬT — bộ kiểm chạy pattern trên nó lúc lưu, và nó là ca test sống của dòng này. */
  @Column({ name: 'sample_text', type: 'text' })
  sampleText: string;

  @Column({ name: 'debit_sample_text', type: 'text', nullable: true })
  debitSampleText: string | null;

  @Column({ type: 'boolean', default: true })
  enabled: boolean;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
