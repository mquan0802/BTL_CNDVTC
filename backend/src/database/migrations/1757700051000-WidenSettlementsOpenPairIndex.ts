import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * QT-18 mở rộng: mỗi cặp thành viên chỉ có MỘT thanh toán đang mở — PENDING hoặc AWAITING_CONFIRMATION.
 * Trước đây index chỉ phủ PENDING nên bấm "Tôi đã chuyển" nhiều lần đẻ nhiều dòng AWAITING trùng nhau.
 * Giữ tên index cũ để lớp bắt 23505 trong service và các test không phải đổi.
 *
 * Tạo index sẽ thất bại nếu dữ liệu còn cặp trùng — dọn trước (hủy bớt) rồi mới chạy.
 */
export class WidenSettlementsOpenPairIndex1757700051000 implements MigrationInterface {
  name = 'WidenSettlementsOpenPairIndex1757700051000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "UQ_settlements_pending_pair"`);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_settlements_pending_pair" ON "settlements" (
        "group_id", LEAST("payer_member_id", "payee_member_id"), GREATEST("payer_member_id", "payee_member_id")
      ) WHERE "status" IN ('PENDING', 'AWAITING_CONFIRMATION')
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "UQ_settlements_pending_pair"`);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_settlements_pending_pair" ON "settlements" (
        "group_id", LEAST("payer_member_id", "payee_member_id"), GREATEST("payer_member_id", "payee_member_id")
      ) WHERE "status" = 'PENDING'
    `);
  }
}
