import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Lời mời vào nhóm qua deep link (LINK) hoặc mã QR (QR) — Mục 7.2, schema.md 4.19.
 * Token lưu nguyên bản vì trưởng nhóm cần hiện lại mã QR và thành viên cần lấy lại
 * deep link bất cứ lúc nào; token là chuỗi ngẫu nhiên 32 byte, vô hiệu hóa được.
 */
export class CreateGroupInvites1757700020000 implements MigrationInterface {
  name = 'CreateGroupInvites1757700020000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_invites" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "type" varchar(10) NOT NULL,
        "token" varchar(64) NOT NULL,
        "expires_at" timestamptz,
        "revoked_at" timestamptz,
        "created_by" uuid NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_group_invites" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_group_invites_token" UNIQUE ("token"),
        CONSTRAINT "CHK_group_invites_type" CHECK ("type" IN ('LINK', 'QR')),
        CONSTRAINT "CHK_group_invites_qr_expiry" CHECK ("type" = 'LINK' OR "expires_at" IS NOT NULL),
        CONSTRAINT "FK_group_invites_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_group_invites_created_by" FOREIGN KEY ("created_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_group_invites_active_link" ON "group_invites" ("group_id")
      WHERE "type" = 'LINK' AND "revoked_at" IS NULL
    `);
    await queryRunner.query(`CREATE INDEX "IDX_group_invites_group" ON "group_invites" ("group_id")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_invites"`);
  }
}
