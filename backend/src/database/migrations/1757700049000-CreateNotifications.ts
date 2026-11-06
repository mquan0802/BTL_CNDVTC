import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Sự kiện thông báo, đồng thời là hộp thư in-app (spec cổng thông báo, Mục 6.4).
 *
 * `created_at` là `timestamptz(3)` CÓ CHỦ Ý: con trỏ phân trang đi qua `Date` của JavaScript
 * (chính xác tới mili-giây), trong khi `now()` mặc định của Postgres chính xác tới micro-giây.
 * Hai dòng cùng mili-giây nhưng khác micro-giây sẽ bị bỏ sót giữa hai trang nếu cột không bị làm tròn.
 */
export class CreateNotifications1757700049000 implements MigrationInterface {
  name = 'CreateNotifications1757700049000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notifications" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "type" varchar(40) NOT NULL,
        "title" varchar(200) NOT NULL,
        "body" text NOT NULL,
        "data" jsonb NOT NULL DEFAULT '{}'::jsonb,
        "expires_at" timestamptz NOT NULL,
        "read_at" timestamptz,
        "created_at" timestamptz(3) NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notifications" PRIMARY KEY ("id"),
        CONSTRAINT "FK_notifications_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_notifications_user_created" ON "notifications" ("user_id", "created_at" DESC, "id" DESC)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notifications"`);
  }
}
