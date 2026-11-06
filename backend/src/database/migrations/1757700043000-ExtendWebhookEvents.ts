import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Hai thay đổi cho cổng lắng nghe (spec Mục 2.4, 6.2, 10.2):
 *
 * 1. `failure_reason` — vì sao một sự kiện chưa/không được xử lý (PARSE_FAILED,
 *    SETTLEMENT_ALREADY_FINAL…). Màn quản trị và màn chi tiết thanh toán đếm theo cột này.
 * 2. `idempotency_key` cho phép NULL. Dòng bị từ chối ở lớp 0–2 (thiết bị lạ, chữ ký sai, quá
 *    hạn) không có khoá đáng tin nên để NULL; Postgres cho nhiều NULL trong cột UNIQUE. Nhờ đó
 *    chỉ yêu cầu ĐÃ KÝ ĐÚNG mới chiếm được một khoá: yêu cầu giả mạo mang khoá của một giao
 *    dịch thật không va UNIQUE, và cũng không chiếm chỗ trước được giao dịch thật.
 */
export class ExtendWebhookEvents1757700043000 implements MigrationInterface {
  name = 'ExtendWebhookEvents1757700043000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "webhook_events" ALTER COLUMN "idempotency_key" DROP NOT NULL`);
    await queryRunner.query(`ALTER TABLE "webhook_events" ADD COLUMN "failure_reason" varchar(40)`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "webhook_events" DROP COLUMN "failure_reason"`);
    // Khôi phục NOT NULL cần bỏ các dòng bằng chứng bị từ chối trước.
    await queryRunner.query(`DELETE FROM "webhook_events" WHERE "idempotency_key" IS NULL`);
    await queryRunner.query(`ALTER TABLE "webhook_events" ALTER COLUMN "idempotency_key" SET NOT NULL`);
  }
}
