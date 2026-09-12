import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhật ký nhóm, chỉ thêm — không có API sửa hay xóa, kể cả cho chủ nhóm
 * và quản trị viên (Mục 5, QT-10).
 *
 * Cố ý **không có khóa ngoại nào** trong bảng này, kể cả `group_id` và
 * `actor_user_id` — quyết định có chủ đích để cả bảng nhất quán một kiểu,
 * vì `target_id` vốn đã đa hình (trỏ tới `expenses`, `settlements`,
 * `group_members`... tùy `target_type`) nên không thể mang khóa ngoại.
 * Đổi lại, mọi lệnh ghi nhật ký đều nằm cùng transaction với thao tác
 * nghiệp vụ sinh ra nó và lấy `group_id`/`actor_user_id` trực tiếp từ bản
 * ghi vừa ghi, không lấy từ đầu vào người dùng — rủi ro ghi sai id vì vậy
 * rất thấp trong thực tế.
 *
 * `before_data`/`after_data` lưu dạng `jsonb` để chứa được ảnh chụp của bất
 * kỳ loại bản ghi nào mà không cần một cột cho mỗi loại.
 */
export class CreateLedgerEntries1757700016000 implements MigrationInterface {
  name = 'CreateLedgerEntries1757700016000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "ledger_entries" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "actor_user_id" uuid NOT NULL,
        "action" varchar(50) NOT NULL,
        "target_type" varchar(50) NOT NULL,
        "target_id" uuid NOT NULL,
        "before_data" jsonb,
        "after_data" jsonb,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_ledger_entries" PRIMARY KEY ("id")
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_ledger_entries_group_created_at" ON "ledger_entries" (
        "group_id", "created_at" DESC
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_ledger_entries_target" ON "ledger_entries" ("target_type", "target_id")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "ledger_entries"`);
  }
}
