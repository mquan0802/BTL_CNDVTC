import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bảng tài khoản đăng nhập (Mục 5 đặc tả).
 *
 * `pgcrypto` được bật ở đây vì đây là migration đầu tiên — mọi bảng sau
 * dùng chung `gen_random_uuid()` để sinh khóa chính.
 *
 * `password_hash` phục vụ đường đăng nhập demo bằng email/mật khẩu (Mục 7.1),
 * chỉ dành cho tài khoản seed sẵn nên luôn NULL với người dùng đăng nhập Google.
 *
 * `bank_*` lưu tài khoản nhận tiền để sinh mã VietQR khi người khác thanh
 * toán cho mình (Mục 9.2) — không phải dữ liệu ngân hàng thật, chỉ là chuỗi
 * hiển thị lên QR giả lập.
 */
export class CreateUsers1757700001000 implements MigrationInterface {
  name = 'CreateUsers1757700001000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`CREATE EXTENSION IF NOT EXISTS pgcrypto`);

    await queryRunner.query(`
      CREATE TABLE "users" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "email" varchar(255) NOT NULL,
        "google_id" varchar(255),
        "password_hash" varchar(255),
        "username" varchar(100) NOT NULL,
        "avatar_url" text,
        "status" varchar(20) NOT NULL DEFAULT 'ACTIVE',
        "bank_code" varchar(20),
        "bank_account_no" varchar(50),
        "bank_account_name" varchar(100),
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_users" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_users_email" UNIQUE ("email"),
        CONSTRAINT "UQ_users_google_id" UNIQUE ("google_id"),
        CONSTRAINT "CHK_users_status" CHECK ("status" IN ('ACTIVE', 'LOCKED'))
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "users"`);
  }
}
