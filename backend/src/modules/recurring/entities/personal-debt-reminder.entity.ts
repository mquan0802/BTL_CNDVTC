import { Column, Entity, PrimaryColumn } from 'typeorm';

/**
 * Một dòng = chủ nợ này đã nhắc người nợ này vào ngày này (giờ VN). Khoá chính ghép là cơ chế chống nhắc
 * quá 1 lần/cặp/ngày, kể cả khi hai request chạy song song (spec nhắc nợ cá nhân, Mục 3.1).
 */
@Entity('personal_debt_reminders')
export class PersonalDebtReminderEntity {
  @PrimaryColumn({ name: 'creditor_member_id', type: 'uuid' })
  creditorMemberId: string;

  @PrimaryColumn({ name: 'debtor_member_id', type: 'uuid' })
  debtorMemberId: string;

  @PrimaryColumn({ name: 'sent_on', type: 'date' })
  sentOn: string;

  @Column({ name: 'creditor_user_id', type: 'uuid', nullable: true })
  creditorUserId: string | null;

  @Column({ name: 'debtor_user_id', type: 'uuid', nullable: true })
  debtorUserId: string | null;
}
