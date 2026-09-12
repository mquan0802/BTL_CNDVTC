import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhãn phân loại nhóm do từng người dùng tự tạo, chỉ chủ sở hữu nhìn thấy
 * (Mục 5, Mục 7.3). Không phải dữ liệu tài chính nên `owner_id` dùng
 * `ON DELETE CASCADE` — xóa nhãn theo tài khoản không đụng tới một đồng nào.
 */
export class CreateGroupLabels1757700007000 implements MigrationInterface {
  name = 'CreateGroupLabels1757700007000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_labels" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "owner_id" uuid NOT NULL,
        "title" varchar(50) NOT NULL,
        "icon" varchar(50),
        "color" varchar(20),
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_group_labels" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_group_labels_owner_title" UNIQUE ("owner_id", "title"),
        CONSTRAINT "FK_group_labels_owner" FOREIGN KEY ("owner_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_labels"`);
  }
}
