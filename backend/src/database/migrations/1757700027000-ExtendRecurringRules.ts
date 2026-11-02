import { MigrationInterface, QueryRunner } from 'typeorm';

export class ExtendRecurringRules1757700027000 implements MigrationInterface {
  name = 'ExtendRecurringRules1757700027000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        ADD COLUMN "category_id" uuid,
        ADD COLUMN "default_split" jsonb,
        ADD COLUMN "schedule_day" smallint,
        ADD COLUMN "schedule_month" smallint
    `);
    await queryRunner.query(`
      UPDATE "recurring_rules"
      SET
        "schedule_day" = EXTRACT(DAY FROM "next_run_at" AT TIME ZONE 'Asia/Ho_Chi_Minh'),
        "schedule_month" = EXTRACT(MONTH FROM "next_run_at" AT TIME ZONE 'Asia/Ho_Chi_Minh')
    `);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        ALTER COLUMN "schedule_day" SET NOT NULL,
        ALTER COLUMN "schedule_month" SET NOT NULL,
        ADD CONSTRAINT "FK_recurring_rules_category" FOREIGN KEY ("category_id")
          REFERENCES "expense_categories" ("id") ON DELETE SET NULL
    `);
    await queryRunner.query(`
      UPDATE "recurring_rules" SET "is_active" = false WHERE "default_split" IS NULL
    `);
    await queryRunner.query(`
      CREATE TABLE "recurring_runs" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "rule_id" uuid NOT NULL,
        "period_key" varchar(40) NOT NULL,
        "scheduled_for" timestamptz NOT NULL,
        "status" varchar(20) NOT NULL DEFAULT 'PENDING',
        "expense_id" uuid,
        "confirmed_by" uuid,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_recurring_runs" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_recurring_runs_rule_period" UNIQUE ("rule_id", "period_key"),
        CONSTRAINT "CHK_recurring_runs_status" CHECK ("status" IN ('PENDING', 'COMPLETED', 'SKIPPED')),
        CONSTRAINT "FK_recurring_runs_rule" FOREIGN KEY ("rule_id")
          REFERENCES "recurring_rules" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_recurring_runs_expense" FOREIGN KEY ("expense_id")
          REFERENCES "expenses" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_recurring_runs_confirmed_by" FOREIGN KEY ("confirmed_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);
    await queryRunner.query(`
      CREATE INDEX "IDX_recurring_runs_status_scheduled_for"
      ON "recurring_runs" ("status", "scheduled_for")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "recurring_runs"`);
    await queryRunner.query(`ALTER TABLE "recurring_rules" DROP CONSTRAINT "FK_recurring_rules_category"`);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        DROP COLUMN "schedule_month",
        DROP COLUMN "schedule_day",
        DROP COLUMN "default_split",
        DROP COLUMN "category_id"
    `);
  }
}
