import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Refresh token phía máy chủ (Mục 7.1, QT-14).
 *
 * Lưu bằng bảng Postgres thay vì chỉ ở Redis theo yêu cầu của G0-1, để đăng
 * xuất/thu hồi có bằng chứng bền vững. `token_hash` lưu hash chứ không lưu
 * token thô — lộ cơ sở dữ liệu không đồng nghĩa lộ token dùng được.
 *
 * `revoked_at` phục vụ xoay vòng (rotation) và "đăng xuất mọi thiết bị":
 * thu hồi là UPDATE đặt cột này, không xóa dòng, để vẫn còn dấu vết.
 */
export class CreateRefreshTokens1757700002000 implements MigrationInterface {
  name = 'CreateRefreshTokens1757700002000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "refresh_tokens" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "token_hash" varchar(255) NOT NULL,
        "expires_at" timestamptz NOT NULL,
        "revoked_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_refresh_tokens" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_refresh_tokens_token_hash" UNIQUE ("token_hash"),
        CONSTRAINT "FK_refresh_tokens_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_refresh_tokens_user_id" ON "refresh_tokens" ("user_id")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "refresh_tokens"`);
  }
}
