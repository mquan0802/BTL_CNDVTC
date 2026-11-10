import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Spec 2026-11-10 (chi tiêu định kỳ & lịch nhắc nợ), Mục B2.
 * - `kind`: một bảng cho cả quy tắc chi định kỳ (EXPENSE) lẫn lịch nhắc nợ (DEBT_REMINDER).
 * - `ends_on`: ngày kết thúc theo giờ VN, có tính; NULL = chạy mãi.
 * - `paused_at` / `pause_reason`: tạm dừng — chủ nhóm bấm (reason NULL) hoặc hệ thống tự dừng khi lỗi nghiệp vụ.
 * - `debt_reminder_sends`: khoá chính ghép chặn nhắc quá 1 lần / người / nhóm / ngày, kể cả khi cron và
 *   nút nhắc tay chạy cùng lúc (INSERT … ON CONFLICT DO NOTHING RETURNING).
 *
 * CHECK của EXPENSE không bắt `default_split NOT NULL`: migration 1757700054000 để lại dòng EXPENSE cũ
 * có default_split NULL (đã tắt is_active). Service bắt buộc defaultSplit cho mọi quy tắc EXPENSE mới.
 */
export class RecurringKindsAndDebtReminders1757700058000 implements MigrationInterface {
  name = 'RecurringKindsAndDebtReminders1757700058000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        ADD COLUMN "kind" varchar(20) NOT NULL DEFAULT 'EXPENSE',
        ADD COLUMN "ends_on" date,
        ADD COLUMN "paused_at" timestamptz,
        ADD COLUMN "pause_reason" varchar(200),
        ALTER COLUMN "payer_member_id" DROP NOT NULL,
        ALTER COLUMN "default_split_type" DROP NOT NULL
    `);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        ADD CONSTRAINT "CHK_recurring_rules_kind" CHECK ("kind" IN ('EXPENSE', 'DEBT_REMINDER')),
        ADD CONSTRAINT "CHK_recurring_rules_kind_fields" CHECK (
          ("kind" = 'EXPENSE' AND "payer_member_id" IS NOT NULL AND "default_split_type" IS NOT NULL)
          OR (
            "kind" = 'DEBT_REMINDER'
            AND "payer_member_id" IS NULL
            AND "default_split_type" IS NULL
            AND "default_split" IS NULL
            AND "amount" IS NULL
            AND "frequency" <> 'DAILY'
          )
        )
    `);
    await queryRunner.query(`DROP INDEX "IDX_recurring_rules_next_run_at"`);
    await queryRunner.query(`
      CREATE INDEX "IDX_recurring_rules_next_run_at" ON "recurring_rules" ("next_run_at")
      WHERE "is_active" = true AND "paused_at" IS NULL
    `);
    await queryRunner.query(`
      CREATE TABLE "debt_reminder_sends" (
        "group_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "sent_on" date NOT NULL,
        CONSTRAINT "PK_debt_reminder_sends" PRIMARY KEY ("group_id", "user_id", "sent_on"),
        CONSTRAINT "FK_debt_reminder_sends_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_debt_reminder_sends_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "debt_reminder_sends"`);
    await queryRunner.query(`
      DELETE FROM "recurring_runs"
      WHERE "rule_id" IN (SELECT "id" FROM "recurring_rules" WHERE "kind" = 'DEBT_REMINDER')
    `);
    await queryRunner.query(`DELETE FROM "recurring_rules" WHERE "kind" = 'DEBT_REMINDER'`);
    await queryRunner.query(`DROP INDEX "IDX_recurring_rules_next_run_at"`);
    await queryRunner.query(`
      CREATE INDEX "IDX_recurring_rules_next_run_at" ON "recurring_rules" ("next_run_at")
      WHERE "is_active" = true
    `);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        DROP CONSTRAINT "CHK_recurring_rules_kind_fields",
        DROP CONSTRAINT "CHK_recurring_rules_kind",
        ALTER COLUMN "payer_member_id" SET NOT NULL,
        ALTER COLUMN "default_split_type" SET NOT NULL,
        DROP COLUMN "pause_reason",
        DROP COLUMN "paused_at",
        DROP COLUMN "ends_on",
        DROP COLUMN "kind"
    `);
  }
}
