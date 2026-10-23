import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Cho phép thu hồi một payment intent và sinh mã mới thay thế (spec "vô hiệu
 * hóa QR cũ"). `expires_at` giữ nghĩa hết hạn tự nhiên (15 phút); `revoked_at`
 * là thu hồi chủ động (hết hạn hoặc người dùng bấm "Tạo mã mới"). Cả hai đều
 * dẫn tới cùng một việc: dòng cũ không còn "đang hiệu lực" nữa.
 *
 * `UQ_payment_intents_settlement` (1-1 vĩnh viễn) được thay bằng partial unique
 * index chỉ áp cho dòng còn hiệu lực — một settlement có nhiều dòng payment_intents
 * theo thời gian, nhưng tối đa một dòng `revoked_at IS NULL` tại một thời điểm.
 * `ref_code` vẫn UNIQUE toàn cục để tra ngược được mã cũ khi tiền về muộn.
 */
export class AddPaymentIntentRevocation1757700027000 implements MigrationInterface {
  name = 'AddPaymentIntentRevocation1757700027000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "payment_intents" ADD COLUMN "revoked_at" timestamptz`);
    await queryRunner.query(`ALTER TABLE "payment_intents" DROP CONSTRAINT "UQ_payment_intents_settlement"`);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "uq_payment_intents_active"
        ON "payment_intents" ("settlement_id")
        WHERE "revoked_at" IS NULL
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "uq_payment_intents_active"`);
    // Khôi phục UNIQUE cũ cần đúng 1 dòng/settlement — xóa các dòng đã thu hồi trước.
    await queryRunner.query(`DELETE FROM "payment_intents" WHERE "revoked_at" IS NOT NULL`);
    await queryRunner.query(
      `ALTER TABLE "payment_intents" ADD CONSTRAINT "UQ_payment_intents_settlement" UNIQUE ("settlement_id")`
    );
    await queryRunner.query(`ALTER TABLE "payment_intents" DROP COLUMN "revoked_at"`);
  }
}
