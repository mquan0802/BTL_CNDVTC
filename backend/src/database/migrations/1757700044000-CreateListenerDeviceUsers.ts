import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Một máy, nhiều tài khoản (spec cổng lắng nghe, Mục 12.2). Thiết bị vẫn là MỘT danh tính (một
 * deviceId, một secret); bảng này ghi tài khoản nào được gắn vào nó. Kiểm chủ khi đối soát đọc
 * bảng này thay cho `listener_devices.user_id` — cột đó giữ lại, nghĩa là người đăng ký đầu tiên.
 */
export class CreateListenerDeviceUsers1757700044000 implements MigrationInterface {
  name = 'CreateListenerDeviceUsers1757700044000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "listener_device_users" (
        "device_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "linked_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_listener_device_users" PRIMARY KEY ("device_id", "user_id"),
        CONSTRAINT "FK_listener_device_users_device" FOREIGN KEY ("device_id")
          REFERENCES "listener_devices" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_listener_device_users_user" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);
    await queryRunner.query(`CREATE INDEX "IDX_listener_device_users_user" ON "listener_device_users" ("user_id")`);
    // Dữ liệu cũ: mỗi thiết bị gắn đúng người đã đăng ký nó.
    await queryRunner.query(
      `INSERT INTO "listener_device_users" ("device_id", "user_id") SELECT "id", "user_id" FROM "listener_devices"`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "listener_device_users"`);
  }
}
