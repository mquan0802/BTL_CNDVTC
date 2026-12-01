import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bỏ `listener_devices.user_id`. Từ khi có `listener_device_users` (migration 1757700044000) không code nào
 * đọc cột này nữa, mà khoá ngoại `ON DELETE CASCADE` của nó còn gây hại: xoá tài khoản đăng ký đầu tiên
 * thì xoá luôn thiết bị và mọi liên kết, các tài khoản khác đang gắn vào máy mất thiết bị oan.
 */
export class DropListenerDevicesUserId1757700065000 implements MigrationInterface {
  name = 'DropListenerDevicesUserId1757700065000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    // DROP COLUMN tự bỏ khoá ngoại và chỉ mục chỉ dựa trên cột này.
    await queryRunner.query(`ALTER TABLE "listener_devices" DROP COLUMN "user_id"`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    // Khôi phục gần đúng: người gắn sớm nhất. Thiết bị không còn ai gắn thì để NULL, nên cột không NOT NULL như cũ.
    await queryRunner.query(`ALTER TABLE "listener_devices" ADD COLUMN "user_id" uuid`);
    await queryRunner.query(`
      UPDATE "listener_devices" d SET "user_id" = (
        SELECT l."user_id" FROM "listener_device_users" l WHERE l."device_id" = d."id" ORDER BY l."linked_at" LIMIT 1
      )
    `);
    await queryRunner.query(
      `ALTER TABLE "listener_devices" ADD CONSTRAINT "FK_listener_devices_user"
       FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE CASCADE`
    );
    await queryRunner.query(`CREATE INDEX "IDX_listener_devices_user" ON "listener_devices" ("user_id")`);
  }
}
