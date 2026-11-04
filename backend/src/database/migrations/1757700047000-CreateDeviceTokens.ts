import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Token FCM của từng thiết bị (spec cổng thông báo, Mục 6.2). `token` UNIQUE là ràng buộc bảo
 * mật, không phải chống trùng cho gọn: một máy lần lượt đăng nhập hai tài khoản thì thông báo
 * của người cũ không được tiếp tục nổ trên máy người mới. Đăng ký token dùng upsert theo `token`.
 */
export class CreateDeviceTokens1757700047000 implements MigrationInterface {
  name = 'CreateDeviceTokens1757700047000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "device_tokens" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "token" text NOT NULL,
        "platform" varchar(10) NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "last_seen_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_device_tokens" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_device_tokens_token" UNIQUE ("token"),
        CONSTRAINT "CHK_device_tokens_platform" CHECK ("platform" IN ('android', 'ios', 'web')),
        CONSTRAINT "FK_device_tokens_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);

    await queryRunner.query(`CREATE INDEX "IDX_device_tokens_user_id" ON "device_tokens" ("user_id")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "device_tokens"`);
  }
}
