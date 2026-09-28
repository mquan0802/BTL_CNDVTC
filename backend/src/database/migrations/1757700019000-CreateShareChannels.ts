import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Danh mục kênh chia sẻ liên kết kết bạn (Mục 7.2, 7.10). Seed ba kênh ban
 * đầu thẳng trong migration vì đây là dữ liệu danh mục, không phụ thuộc môi
 * trường như tài khoản demo.
 */
export class CreateShareChannels1757700019000 implements MigrationInterface {
  name = 'CreateShareChannels1757700019000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "share_channels" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "key" varchar(30) NOT NULL,
        "label" varchar(100) NOT NULL,
        "icon_url" text,
        "launch_type" varchar(30) NOT NULL,
        "url_template" text,
        "enabled" boolean NOT NULL DEFAULT true,
        "sort_order" int NOT NULL DEFAULT 0,
        CONSTRAINT "PK_share_channels" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_share_channels_key" UNIQUE ("key"),
        CONSTRAINT "CHK_share_channels_launch_type" CHECK (
          "launch_type" IN ('url_template', 'copy_then_open', 'system_share')
        )
      )
    `);

    await queryRunner.query(`
      INSERT INTO "share_channels" ("key", "label", "launch_type", "url_template", "sort_order") VALUES
        ('sms', 'SMS / Tin nhắn', 'url_template', 'sms:?body={link}', 1),
        ('zalo', 'Zalo', 'copy_then_open', 'zalo://', 2),
        ('other', 'Khác', 'system_share', NULL, 3)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "share_channels"`);
  }
}
