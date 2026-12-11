import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Đồng thuận khoản chi (spec 2026-12-11): khoản chi mới chờ mọi người liên quan đồng thuận rồi mới tính vào
 * số dư. Hai trạng thái mới nằm ngoài `IN ('ACTIVE','LOCKED')` nên mọi truy vấn số dư tự loại chúng.
 * Khoản chi cũ giữ nguyên trạng thái, không sinh dòng đồng thuận (ĐT-12).
 */
export class AddExpenseApprovals1757700066000 implements MigrationInterface {
  name = 'AddExpenseApprovals1757700066000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "expenses" DROP CONSTRAINT "CHK_expenses_status"`);
    await queryRunner.query(`
      ALTER TABLE "expenses" ADD CONSTRAINT "CHK_expenses_status"
        CHECK ("status" IN ('ACTIVE', 'LOCKED', 'DELETED', 'PENDING_APPROVAL', 'REJECTED'))
    `);
    await queryRunner.query(`
      CREATE TABLE "expense_approvals" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "expense_id" uuid NOT NULL,
        "group_member_id" uuid NOT NULL,
        "decision" varchar(10) NOT NULL DEFAULT 'PENDING',
        "reason" varchar(500),
        "decided_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_expense_approvals" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_expense_approvals_expense_member" UNIQUE ("expense_id", "group_member_id"),
        CONSTRAINT "CHK_expense_approvals_decision" CHECK ("decision" IN ('PENDING', 'APPROVED', 'REJECTED')),
        CONSTRAINT "CHK_expense_approvals_reason" CHECK ("decision" <> 'REJECTED' OR "reason" IS NOT NULL),
        CONSTRAINT "FK_expense_approvals_expense" FOREIGN KEY ("expense_id")
          REFERENCES "expenses" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_expense_approvals_group_member" FOREIGN KEY ("group_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_expense_approvals_group_member_id" ON "expense_approvals" ("group_member_id")`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "expense_approvals"`);
    // Khoản chưa duyệt chưa từng tính vào số dư — coi như đã xoá để không lén vào số dư sau khi revert.
    await queryRunner.query(
      `UPDATE "expenses" SET "status" = 'DELETED' WHERE "status" IN ('PENDING_APPROVAL', 'REJECTED')`
    );
    await queryRunner.query(`ALTER TABLE "expenses" DROP CONSTRAINT "CHK_expenses_status"`);
    await queryRunner.query(`
      ALTER TABLE "expenses" ADD CONSTRAINT "CHK_expenses_status"
        CHECK ("status" IN ('ACTIVE', 'LOCKED', 'DELETED'))
    `);
  }
}
