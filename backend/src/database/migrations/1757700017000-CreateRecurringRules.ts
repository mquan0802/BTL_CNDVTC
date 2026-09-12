import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Quy tắc chi tiêu định kỳ do chủ nhóm tạo (Mục 5, Mục 7.6).
 *
 * `amount` được phép NULL vì dịch vụ biến động (điện, nước) dùng chế độ
 * "cần xác nhận" — số tiền chỉ có khi người phụ trách nhập lúc đến hạn.
 * Dịch vụ cố định (`requires_confirmation = false`) luôn có `amount` sẵn.
 */
export class CreateRecurringRules1757700017000 implements MigrationInterface {
  name = 'CreateRecurringRules1757700017000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "recurring_rules" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "title" varchar(200) NOT NULL,
        "frequency" varchar(20) NOT NULL,
        "amount" DECIMAL(20, 0),
        "default_split_type" varchar(20) NOT NULL,
        "payer_member_id" uuid NOT NULL,
        "requires_confirmation" boolean NOT NULL DEFAULT true,
        "is_active" boolean NOT NULL DEFAULT true,
        "next_run_at" timestamptz NOT NULL,
        "last_run_at" timestamptz,
        "created_by" uuid NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_recurring_rules" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_recurring_rules_amount_non_negative" CHECK ("amount" IS NULL OR "amount" >= 0),
        CONSTRAINT "CHK_recurring_rules_frequency" CHECK (
          "frequency" IN ('DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY')
        ),
        CONSTRAINT "CHK_recurring_rules_split_type" CHECK (
          "default_split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE', 'SHARE')
        ),
        CONSTRAINT "FK_recurring_rules_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_recurring_rules_payer_member" FOREIGN KEY ("payer_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_recurring_rules_created_by" FOREIGN KEY ("created_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_recurring_rules_group_id" ON "recurring_rules" ("group_id")
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_recurring_rules_next_run_at" ON "recurring_rules" ("next_run_at")
      WHERE "is_active" = true
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "recurring_rules"`);
  }
}
