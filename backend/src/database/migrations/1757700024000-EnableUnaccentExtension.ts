import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bật extension `unaccent` để tìm khoản chi theo từ khóa không dấu (G2-4,
 * Mục 7.11) — "da lat" phải khớp "Đà Lạt". Không đổi schema bảng nào.
 */
export class EnableUnaccentExtension1757700024000 implements MigrationInterface {
  name = 'EnableUnaccentExtension1757700024000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`CREATE EXTENSION IF NOT EXISTS unaccent`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP EXTENSION IF EXISTS unaccent`);
  }
}
