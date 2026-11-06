import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Cài đặt bật/tắt của người dùng theo (kênh, loại) — spec cổng thông báo, Mục 6.3.
 * KHÔNG CÓ DÒNG nghĩa là dùng mặc định của loại (bật). Người dùng mới có đúng 0 dòng, và bảng
 * chỉ lưu những chỗ họ thật sự đổi ý — nên cũng không cần job tạo dòng mặc định khi admin thêm kênh.
 */
export class CreateNotificationPreferences1757700048000 implements MigrationInterface {
  name = 'CreateNotificationPreferences1757700048000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_preferences" (
        "user_id" uuid NOT NULL,
        "channel_key" varchar(30) NOT NULL,
        "type" varchar(40) NOT NULL,
        "enabled" boolean NOT NULL,
        CONSTRAINT "PK_notification_preferences" PRIMARY KEY ("user_id", "channel_key", "type"),
        CONSTRAINT "FK_notification_preferences_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_notification_preferences_channel" FOREIGN KEY ("channel_key")
          REFERENCES "notification_channels" ("key") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_preferences"`);
  }
}
