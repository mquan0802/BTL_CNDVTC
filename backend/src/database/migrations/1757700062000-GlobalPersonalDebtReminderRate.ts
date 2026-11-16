import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * QT-15 applies to a creditor/debtor account pair, even when they share several groups.
 * Preserve the existing member-scoped rows while adding the account-level unique key.
 */
export class GlobalPersonalDebtReminderRate1757700062000 implements MigrationInterface {
  name = 'GlobalPersonalDebtReminderRate1757700062000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "personal_debt_reminders"
        ADD COLUMN "creditor_user_id" uuid,
        ADD COLUMN "debtor_user_id" uuid
    `);
    await queryRunner.query(`
      WITH ranked AS (
        SELECT r.ctid,
               creditor."user_id" AS creditor_user_id,
               debtor."user_id" AS debtor_user_id,
               ROW_NUMBER() OVER (
                 PARTITION BY creditor."user_id", debtor."user_id", r."sent_on"
                 ORDER BY r."creditor_member_id", r."debtor_member_id"
               ) AS row_number
          FROM "personal_debt_reminders" r
          JOIN "group_members" creditor ON creditor."id" = r."creditor_member_id"
          JOIN "group_members" debtor ON debtor."id" = r."debtor_member_id"
      )
      UPDATE "personal_debt_reminders" r
         SET "creditor_user_id" = ranked.creditor_user_id,
             "debtor_user_id" = ranked.debtor_user_id
        FROM ranked
       WHERE r.ctid = ranked.ctid AND ranked.row_number = 1
    `);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_personal_debt_reminders_user_pair_day"
        ON "personal_debt_reminders" ("creditor_user_id", "debtor_user_id", "sent_on")
        WHERE "creditor_user_id" IS NOT NULL AND "debtor_user_id" IS NOT NULL
    `);
    await queryRunner.query(`
      ALTER TABLE "personal_debt_reminders"
        ADD CONSTRAINT "FK_personal_debt_reminders_creditor_user"
          FOREIGN KEY ("creditor_user_id") REFERENCES "users" ("id") ON DELETE CASCADE,
        ADD CONSTRAINT "FK_personal_debt_reminders_debtor_user"
          FOREIGN KEY ("debtor_user_id") REFERENCES "users" ("id") ON DELETE CASCADE
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "UQ_personal_debt_reminders_user_pair_day"`);
    await queryRunner.query(`
      ALTER TABLE "personal_debt_reminders"
        DROP CONSTRAINT "FK_personal_debt_reminders_creditor_user",
        DROP CONSTRAINT "FK_personal_debt_reminders_debtor_user",
        DROP COLUMN "creditor_user_id",
        DROP COLUMN "debtor_user_id"
    `);
  }
}
