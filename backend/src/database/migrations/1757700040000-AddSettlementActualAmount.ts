import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * QĐ-G (spec cổng lắng nghe, Mục 4.6): `amount` giữ nguyên số đã yêu cầu — bất biến; số thực
 * nhận do ngân hàng báo về ghi riêng vào `actual_amount`. Số dư tính bằng
 * `COALESCE(actual_amount, amount)`. NULL = chưa có số thực nhận (thanh toán thủ công).
 */
export class AddSettlementActualAmount1757700040000 implements MigrationInterface {
  name = 'AddSettlementActualAmount1757700040000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "settlements" ADD COLUMN "actual_amount" decimal(20,0)`);
    // NULL vượt qua CHECK; chỉ chặn ghi số 0 hoặc âm.
    await queryRunner.query(
      `ALTER TABLE "settlements" ADD CONSTRAINT "CHK_settlements_actual_amount_positive" CHECK ("actual_amount" > 0)`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "settlements" DROP CONSTRAINT "CHK_settlements_actual_amount_positive"`);
    await queryRunner.query(`ALTER TABLE "settlements" DROP COLUMN "actual_amount"`);
  }
}
