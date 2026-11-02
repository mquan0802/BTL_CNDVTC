import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * `GET /groups` tra nhãn theo `group_id`, nhưng khóa chính ghép của
 * `group_label_map` đặt `group_label_id` trước nên không dùng được cho truy vấn
 * này — thiếu index là quét toàn bảng, kích thước tăng theo (số user × số nhóm).
 */
export class AddGroupLabelMapGroupIndex1757700026000 implements MigrationInterface {
  name = 'AddGroupLabelMapGroupIndex1757700026000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`CREATE INDEX "IDX_group_label_map_group_id" ON "group_label_map" ("group_id")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "IDX_group_label_map_group_id"`);
  }
}
