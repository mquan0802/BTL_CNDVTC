import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Khóa chống trùng cho thao tác gửi từ hàng đợi ngoại tuyến của ứng dụng
 * di động (QT-23, Mục 7.14) — tách khỏi `webhook_events` vì hai nguồn phát
 * sinh khác nhau (thiết bị người dùng so với cổng thanh toán).
 *
 * `target_id` không mang khóa ngoại vì đa hình (có thể trỏ tới một
 * `expenses`, một `settlements`, v.v. tùy `target_type`) — giống cách xử
 * lý `target_id` của `ledger_entries`. `user_id` vẫn giữ khóa ngoại vì cột
 * này luôn gắn với đúng một tài khoản.
 */
export class CreateIdempotencyKeys1757700015000 implements MigrationInterface {
  name = 'CreateIdempotencyKeys1757700015000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "idempotency_keys" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "key" varchar(128) NOT NULL,
        "user_id" uuid NOT NULL,
        "target_type" varchar(50) NOT NULL,
        "target_id" uuid,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_idempotency_keys" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_idempotency_keys_key" UNIQUE ("key"),
        CONSTRAINT "FK_idempotency_keys_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "idempotency_keys"`);
  }
}
