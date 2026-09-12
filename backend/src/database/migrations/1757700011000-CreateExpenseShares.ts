import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Phần một thành viên phải chịu trong một khoản chi (Mục 5). Tổng các
 * dòng của một `expense_id` phải bằng đúng `expenses.amount` — bất biến
 * này (Mục 6.2, bất biến 1) được kiểm ở tầng service khi tạo, cơ sở dữ
 * liệu chỉ đảm bảo phần còn lại: không âm và không trùng thành viên.
 */
export class CreateExpenseShares1757700011000 implements MigrationInterface {
  name = 'CreateExpenseShares1757700011000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "expense_shares" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "expense_id" uuid NOT NULL,
        "group_member_id" uuid NOT NULL,
        "amount" DECIMAL(20, 0) NOT NULL,
        CONSTRAINT "PK_expense_shares" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_expense_shares_amount_non_negative" CHECK ("amount" >= 0),
        CONSTRAINT "UQ_expense_shares_expense_member" UNIQUE ("expense_id", "group_member_id"),
        CONSTRAINT "FK_expense_shares_expense" FOREIGN KEY ("expense_id")
          REFERENCES "expenses" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_expense_shares_group_member" FOREIGN KEY ("group_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_expense_shares_expense_id" ON "expense_shares" ("expense_id")
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_expense_shares_group_member_id" ON "expense_shares" ("group_member_id")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "expense_shares"`);
  }
}
