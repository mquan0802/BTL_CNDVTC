import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhóm ẩn cho nợ ngoài nhóm (spec 2026-11-18-nhom-an-no-ca-nhan-design.md): mỗi tập người là một nhóm
 * `kind = 'HIDDEN'`, khoá bằng `member_key` (user_id sắp tăng, nối dấu phẩy) để một tập người chỉ có
 * đúng một nhóm ẩn kể cả khi hai request chạy song song. Nhóm sẵn có giữ `GROUP`.
 */
export class AddHiddenGroups1757700063000 implements MigrationInterface {
  name = 'AddHiddenGroups1757700063000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "groups"
        ADD COLUMN "kind" varchar(10) NOT NULL DEFAULT 'GROUP',
        ADD COLUMN "member_key" text,
        ADD CONSTRAINT "CHK_groups_kind" CHECK ("kind" IN ('GROUP', 'HIDDEN')),
        ADD CONSTRAINT "CHK_groups_hidden_key" CHECK (("kind" = 'HIDDEN') = ("member_key" IS NOT NULL))
    `);
    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_groups_hidden_member_key" ON "groups" ("member_key") WHERE "kind" = 'HIDDEN'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP INDEX "UQ_groups_hidden_member_key"`);
    await queryRunner.query(`
      ALTER TABLE "groups"
        DROP CONSTRAINT "CHK_groups_hidden_key",
        DROP CONSTRAINT "CHK_groups_kind",
        DROP COLUMN "member_key",
        DROP COLUMN "kind"
    `);
  }
}
