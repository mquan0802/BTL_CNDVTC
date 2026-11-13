import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Spec 2026-11-13 (nhắc nợ cá nhân), Mục 3.1. Khoá chính ghép chặn một chủ nợ nhắc cùng một người nợ quá
 * 1 lần/ngày (giờ VN), kể cả khi hai request chạy song song (INSERT … ON CONFLICT DO NOTHING RETURNING).
 * Không có group_id vì member_id vốn đã gắn với một nhóm.
 */
export class CreatePersonalDebtReminders1757700060000 implements MigrationInterface {
  name = 'CreatePersonalDebtReminders1757700060000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "personal_debt_reminders" (
        "creditor_member_id" uuid NOT NULL,
        "debtor_member_id" uuid NOT NULL,
        "sent_on" date NOT NULL,
        CONSTRAINT "PK_personal_debt_reminders" PRIMARY KEY ("creditor_member_id", "debtor_member_id", "sent_on"),
        CONSTRAINT "FK_personal_debt_reminders_creditor" FOREIGN KEY ("creditor_member_id")
          REFERENCES "group_members" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_personal_debt_reminders_debtor" FOREIGN KEY ("debtor_member_id")
          REFERENCES "group_members" ("id") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "personal_debt_reminders"`);
  }
}
