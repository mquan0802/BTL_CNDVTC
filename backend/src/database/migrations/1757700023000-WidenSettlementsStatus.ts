import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Sửa lỗi schema: `settlements.status` được tạo ở migration
 * 1757700012000-CreateSettlements với `varchar(20)`, nhưng chính CHECK
 * constraint của migration đó cho phép giá trị 'AWAITING_CONFIRMATION' —
 * dài 21 ký tự, không bao giờ lưu được (lỗi "value too long for type
 * character varying(20)" ngay khi insert). Phát hiện bởi kiểm thử tích hợp
 * G1-6 chạy trên Postgres thật — unit test mock repository nên không bắt
 * được lỗi tầng DB này.
 *
 * Nới cột lên varchar(30) thay vì đúng 21 để có khoảng dư cho giá trị dài
 * hơn về sau, không phải sửa lại lần nữa vì thiếu vài ký tự.
 */
export class WidenSettlementsStatus1757700023000 implements MigrationInterface {
  name = 'WidenSettlementsStatus1757700023000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "settlements" ALTER COLUMN "status" TYPE varchar(30)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "settlements" ALTER COLUMN "status" TYPE varchar(20)
    `);
  }
}
