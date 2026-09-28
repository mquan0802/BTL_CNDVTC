import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bổ sung 2 cột cho khoản chi điều chỉnh (G1-4, Mục 7.4):
 *
 * - `adjusts_expense_id`: liên kết ngược về khoản chi gốc mà khoản chi này
 *   đang bù / điều chỉnh. Khoản chi gốc có thể ACTIVE hoặc LOCKED — người
 *   tạo gốc mới có quyền tạo điều chỉnh.
 * - `adjustment_reason`: lý do điều chỉnh (ví dụ "sai giá", "bổ sung chi
 *   phí chưa ghi nhận") — hiển thị trong nhật ký / danh sách.
 *
 * Không đặt NOT NULL vì đa số khoản chi không phải điều chỉnh. Khóa ngoại
 * ON DELETE RESTRICT để không cho xóa khoản chi gốc nếu còn điều chỉnh gắn
 * vào (bất biến tham chiếu).
 */
export class AddExpenseAdjustmentColumns1757700018000 implements MigrationInterface {
  name = 'AddExpenseAdjustmentColumns1757700018000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "expenses"
      ADD COLUMN "adjusts_expense_id" uuid NULL
    `);
    await queryRunner.query(`
      ALTER TABLE "expenses"
      ADD CONSTRAINT "FK_expenses_adjusts_expense"
      FOREIGN KEY ("adjusts_expense_id")
        REFERENCES "expenses" ("id") ON DELETE RESTRICT
    `);

    await queryRunner.query(`
      ALTER TABLE "expenses"
      ADD COLUMN "adjustment_reason" text NULL
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_expenses_adjusts_expense_id"
      ON "expenses" ("adjusts_expense_id")
      WHERE "adjusts_expense_id" IS NOT NULL
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX IF EXISTS "IDX_expenses_adjusts_expense_id"`);
    await queryRunner.query(`ALTER TABLE "expenses" DROP COLUMN IF EXISTS "adjustment_reason"`);
    await queryRunner.query(`ALTER TABLE "expenses" DROP CONSTRAINT IF EXISTS "FK_expenses_adjusts_expense"`);
    await queryRunner.query(`ALTER TABLE "expenses" DROP COLUMN IF EXISTS "adjusts_expense_id"`);
  }
}
