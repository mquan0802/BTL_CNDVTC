import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Danh mục khoản chi, tự tạo theo từng nhóm (không phải toàn hệ thống) —
 * phục vụ biểu đồ phân bổ theo danh mục (Mục 7.9) và bộ lọc khoản chi
 * (Mục 7.11). `expenses.category_id` tham chiếu bảng này và luôn được
 * phép NULL, vì khoản chi không bắt buộc phải gắn danh mục.
 */
export class CreateExpenseCategories1757700009000 implements MigrationInterface {
  name = 'CreateExpenseCategories1757700009000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "expense_categories" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "name" varchar(50) NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_expense_categories" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_expense_categories_group_name" UNIQUE ("group_id", "name"),
        CONSTRAINT "FK_expense_categories_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "expense_categories"`);
  }
}
