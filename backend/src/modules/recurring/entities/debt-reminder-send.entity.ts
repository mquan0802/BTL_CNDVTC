import { Entity, PrimaryColumn } from 'typeorm';

/** Một dòng = người này đã bị nhắc nợ trong nhóm này vào ngày này (giờ VN). Khoá chính ghép là cơ chế chống trùng. */
@Entity('debt_reminder_sends')
export class DebtReminderSendEntity {
  @PrimaryColumn({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @PrimaryColumn({ name: 'user_id', type: 'uuid' })
  userId: string;

  @PrimaryColumn({ name: 'sent_on', type: 'date' })
  sentOn: string;
}
