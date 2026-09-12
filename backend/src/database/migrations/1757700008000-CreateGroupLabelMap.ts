import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bảng nối gán nhãn cho nhóm (Mục 5). Khóa chính ghép `(group_label_id,
 * group_id)` là đủ — quan hệ này không được tham chiếu từ bảng nào khác
 * nên không cần `id` riêng như `group_members`.
 *
 * Cả hai khóa ngoại `CASCADE`: gỡ nhãn hoặc dữ liệu nhãn không đụng tới
 * số liệu tài chính.
 */
export class CreateGroupLabelMap1757700008000 implements MigrationInterface {
  name = 'CreateGroupLabelMap1757700008000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_label_map" (
        "group_label_id" uuid NOT NULL,
        "group_id" uuid NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_group_label_map" PRIMARY KEY ("group_label_id", "group_id"),
        CONSTRAINT "FK_group_label_map_label" FOREIGN KEY ("group_label_id")
          REFERENCES "group_labels" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_group_label_map_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_label_map"`);
  }
}
