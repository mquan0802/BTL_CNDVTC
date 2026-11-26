import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bỏ kiểu chia `SHARE` ("Theo suất": nhập số tiền từng người, phần còn lại về người trả) — gần như trùng `EXACT`.
 * - Khoản chi `SHARE`: phần chia đã lưu cộng đúng bằng tổng → đổi nhãn sang `EXACT`, không đụng `expense_shares`.
 * - Lịch tự động `SHARE` có số tiền: đổi sang `EXACT`, phần còn lại cộng cho người trả (hoặc người đầu danh sách
 *   nếu người trả không chịu phần nào — đúng QT-04 mà `computeShares` cũ áp dụng), nên số tiền mỗi kỳ không đổi.
 * - Lịch cần xác nhận `SHARE`: `EXACT` bị cấm với số tiền thay đổi theo kỳ → đổi sang chia đều đúng những người
 *   đó và tạm dừng kèm lý do, chủ nhóm sửa lại cách chia rồi chạy tiếp.
 */
export class RemoveShareSplit1757700064000 implements MigrationInterface {
  name = 'RemoveShareSplit1757700064000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`UPDATE "expenses" SET "split_type" = 'EXACT' WHERE "split_type" = 'SHARE'`);

    const rules = (await queryRunner.query(
      `SELECT "id", "amount", "payer_member_id", "requires_confirmation", "default_split"
       FROM "recurring_rules" WHERE "default_split_type" = 'SHARE'`
    )) as Array<{
      id: string;
      amount: string | null;
      payer_member_id: string;
      requires_confirmation: boolean;
      default_split: { shares?: Record<string, string> } | null;
    }>;
    for (const rule of rules) {
      const shares = rule.default_split?.shares ?? {};
      const keys = Object.keys(shares);
      if (!rule.requires_confirmation && rule.amount !== null && keys.length > 0) {
        const amounts: Record<string, string> = {};
        for (const key of keys) amounts[key] = BigInt(shares[key]).toString();
        const remainder = BigInt(rule.amount) - keys.reduce((sum, key) => sum + BigInt(shares[key]), 0n);
        const recipient = rule.payer_member_id in amounts ? rule.payer_member_id : keys[0];
        amounts[recipient] = (BigInt(amounts[recipient]) + remainder).toString();
        await queryRunner.query(
          `UPDATE "recurring_rules" SET "default_split_type" = 'EXACT', "default_split" = $2 WHERE "id" = $1`,
          [rule.id, JSON.stringify({ kind: 'EXACT', amounts })]
        );
      } else {
        await queryRunner.query(
          `UPDATE "recurring_rules"
           SET "default_split_type" = 'EQUAL',
               "default_split" = $2,
               "paused_at" = CASE WHEN "is_active" AND "paused_at" IS NULL THEN now() ELSE "paused_at" END,
               "pause_reason" = CASE WHEN "is_active" AND "paused_at" IS NULL
                 THEN 'Kiểu chia theo suất đã bỏ, sửa lại cách chia rồi chạy lại' ELSE "pause_reason" END
           WHERE "id" = $1`,
          [rule.id, keys.length > 0 ? JSON.stringify({ kind: 'EQUAL', participants: keys }) : null]
        );
      }
    }

    await queryRunner.query(`
      ALTER TABLE "expenses"
        DROP CONSTRAINT "CHK_expenses_split_type",
        ADD CONSTRAINT "CHK_expenses_split_type" CHECK ("split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE'))
    `);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        DROP CONSTRAINT "CHK_recurring_rules_split_type",
        ADD CONSTRAINT "CHK_recurring_rules_split_type"
          CHECK ("default_split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE'))
    `);
  }

  /** Chỉ nới lại ràng buộc; dữ liệu đã đổi sang EXACT/EQUAL không đổi ngược được. */
  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "expenses"
        DROP CONSTRAINT "CHK_expenses_split_type",
        ADD CONSTRAINT "CHK_expenses_split_type" CHECK ("split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE', 'SHARE'))
    `);
    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
        DROP CONSTRAINT "CHK_recurring_rules_split_type",
        ADD CONSTRAINT "CHK_recurring_rules_split_type"
          CHECK ("default_split_type" IN ('EQUAL', 'EXACT', 'PERCENTAGE', 'SHARE'))
    `);
  }
}
