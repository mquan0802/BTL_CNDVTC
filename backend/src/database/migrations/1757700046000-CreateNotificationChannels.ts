import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Danh mục cổng gửi thông báo (spec cổng thông báo, Mục 6.1). Cùng hình dạng với `share_channels`:
 * hành vi nằm trong dữ liệu, admin bật/tắt không cần phát hành lại app. Seed PUSH ngay trong
 * migration vì đây là dữ liệu danh mục, không phụ thuộc môi trường.
 */
export class CreateNotificationChannels1757700046000 implements MigrationInterface {
  name = 'CreateNotificationChannels1757700046000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_channels" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "key" varchar(30) NOT NULL,
        "label" varchar(100) NOT NULL,
        "enabled" boolean NOT NULL DEFAULT true,
        "sort_order" int NOT NULL DEFAULT 0,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notification_channels" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_notification_channels_key" UNIQUE ("key")
      )
    `);

    await queryRunner.query(`
      INSERT INTO "notification_channels" ("key", "label", "sort_order")
      VALUES ('PUSH', 'Thông báo đẩy', 1)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_channels"`);
  }
}
