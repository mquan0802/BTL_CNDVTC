import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Danh tính thiết bị lắng nghe (spec cổng lắng nghe, Mục 2.2). KHÔNG có cột secret:
 * secret = HMAC(LISTENER_MASTER_KEY, id), tính lại mỗi lần — rò rỉ cả bảng không lộ secret nào.
 */
export class CreateListenerDevices1757700042000 implements MigrationInterface {
  name = 'CreateListenerDevices1757700042000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "listener_devices" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "label" varchar(100) NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "last_used_at" timestamptz,
        "revoked_at" timestamptz,
        CONSTRAINT "PK_listener_devices" PRIMARY KEY ("id"),
        CONSTRAINT "FK_listener_devices_user" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);
    await queryRunner.query(`CREATE INDEX "IDX_listener_devices_user" ON "listener_devices" ("user_id")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "listener_devices"`);
  }
}
