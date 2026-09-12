import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Khoản chi (Mục 5, Mục 7.4). Cột đáng chú ý:
 *
 * - `paid_by_member_id` (người đã trả tiền) tách khỏi `created_by` (người
 *   nhập liệu). Hai cột khác nhau vì hệ thống cho phép "tạo khoản chi hộ
 *   người khác" (Mục 7.4) — A ghi nhận "B đã trả tiền taxi". Công thức số
 *   dư ở Mục 6.1 chỉ dùng `paid_by_member_id`.
 * - `paid_by_member_id` trỏ tới `group_members`, không trỏ thẳng `users`,
 *   đúng nguyên tắc Mục 5.
 * - `version` phục vụ khóa lạc quan (QT-19): mọi UPDATE phải kèm điều kiện
 *   `WHERE id = ? AND version = ?`.
 * - `status` có ba giá trị đúng vòng đời Mục 7.4: `ACTIVE`, `LOCKED`,
 *   `DELETED` (xóa mềm).
 * - `amount` là `DECIMAL(20, 0)` không âm theo QĐ-7/Mục 6.6 — DTO phải chặn
 *   số có phần thập phân trước khi tới đây (QT-24), vì cột này làm tròn
 *   âm thầm chứ không báo lỗi.
 * - Index `(group_id, spent_at DESC, id DESC)` phục vụ phân trang theo con
 *   trỏ ở Mục 7.11, theo đúng yêu cầu tối thiểu của G0-1.
 */
export class CreateExpenses1757700010000 implements MigrationInterface {
  name = 'CreateExpenses1757700010000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "expenses" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "title" varchar(200) NOT NULL,
        "description" text,
        "category_id" uuid,
        "paid_by_member_id" uuid NOT NULL,
        "created_by" uuid NOT NULL,
        "amount" DECIMAL(20, 0) NOT NULL,
        "split_type" varchar(20) NOT NULL,
        "receipt_url" text,
        "status" varchar(20) NOT NULL DEFAULT 'ACTIVE',
        "version" integer NOT NULL DEFAULT 1,
        "spent_at" timestamptz NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_expenses" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_expenses_amount_non_negative" CHECK ("amount" >= 0),
        CONSTRAINT "CHK_expenses_split_type" CHECK (
          "split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE', 'SHARE')
        ),
        CONSTRAINT "CHK_expenses_status" CHECK (
          "status" IN ('ACTIVE', 'LOCKED', 'DELETED')
        ),
        CONSTRAINT "FK_expenses_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_expenses_category" FOREIGN KEY ("category_id")
          REFERENCES "expense_categories" ("id") ON DELETE SET NULL,
        CONSTRAINT "FK_expenses_paid_by_member" FOREIGN KEY ("paid_by_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_expenses_created_by" FOREIGN KEY ("created_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_expenses_group_spent_at_id" ON "expenses" (
        "group_id", "spent_at" DESC, "id" DESC
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "expenses"`);
  }
}
