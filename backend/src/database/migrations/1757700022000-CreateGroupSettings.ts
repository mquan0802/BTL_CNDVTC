import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bảng cấu hình nhóm — tách riêng khỏi `groups` để mở rộng thêm setting sau
 * này không phải đụng vào entity nhóm chính. Quan hệ 1-1: mỗi nhóm đúng 1
 * dòng cấu hình. `join_approval`: nhóm cần duyệt yêu cầu vào nhóm hay tự
 * động thêm — áp dụng chung cho cả deep link lẫn mã QR.
 */
export class CreateGroupSettings1757700022000 implements MigrationInterface {
  name = 'CreateGroupSettings1757700022000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_settings" (
        "group_id" uuid PRIMARY KEY REFERENCES "groups"("id") ON DELETE CASCADE,
        "join_approval" varchar(20) NOT NULL DEFAULT 'REQUIRED',
        "updated_at" timestamptz NOT NULL DEFAULT now()
      )
    `);

    await queryRunner.query(`
      INSERT INTO "group_settings" ("group_id") SELECT "id" FROM "groups"
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_settings"`);
  }
}
