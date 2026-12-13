import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

/** Tổ chức tín dụng đối tác (eKYC EK-03). */
@Entity('lenders')
export class LenderEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 30 })
  code: string;

  @Column({ type: 'varchar', length: 100 })
  name: string;

  /** SHA-256 của khoá API; `null` = chưa cấp khoá, không gọi API đối tác được. */
  @Column({ name: 'api_key_hash', type: 'char', length: 64, nullable: true, select: false })
  apiKeyHash: string | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
