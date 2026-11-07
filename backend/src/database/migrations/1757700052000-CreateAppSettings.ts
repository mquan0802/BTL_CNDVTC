import { MigrationInterface, QueryRunner } from 'typeorm';

/** Cấu hình chung admin sửa được (tên, logo, màu chủ đạo). Một dòng duy nhất, chèn sẵn giá trị mặc định. */
export class CreateAppSettings1757700052000 implements MigrationInterface {
  name = 'CreateAppSettings1757700052000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "app_settings" (
        "id" smallint PRIMARY KEY CHECK ("id" = 1),
        "app_name" varchar(50) NOT NULL DEFAULT 'Quản lý chi tiêu nhóm',
        "logo_url" text,
        "primary_color" varchar(7) NOT NULL DEFAULT '#4CAF50',
        "updated_at" timestamptz NOT NULL DEFAULT now()
      )
    `);
    await queryRunner.query(`INSERT INTO "app_settings" ("id") VALUES (1)`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "app_settings"`);
  }
}
