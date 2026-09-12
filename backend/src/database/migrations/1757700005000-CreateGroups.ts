import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhóm chi tiêu (Mục 5).
 *
 * `status` chỉ có hai giá trị theo Mục 7.13: `ACTIVE` (đang hoạt động) và
 * `ARCHIVED` (đã lưu trữ, chỉ-đọc). Không có trạng thái xóa — QT-09 cấm
 * xóa nhóm vĩnh viễn.
 */
export class CreateGroups1757700005000 implements MigrationInterface {
  name = 'CreateGroups1757700005000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "groups" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "name" varchar(150) NOT NULL,
        "avatar_url" text,
        "status" varchar(20) NOT NULL DEFAULT 'ACTIVE',
        "created_by" uuid NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_groups" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_groups_status" CHECK ("status" IN ('ACTIVE', 'ARCHIVED')),
        CONSTRAINT "FK_groups_created_by" FOREIGN KEY ("created_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "groups"`);
  }
}
