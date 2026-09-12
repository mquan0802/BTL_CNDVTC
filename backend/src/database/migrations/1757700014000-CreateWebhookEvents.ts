import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nhật ký thô mọi webhook nhận từ Mock Payment Gateway (Mục 8.2, Mục 9.2).
 *
 * Cố ý **không** có khóa ngoại tới `payment_intents`: bảng này phải ghi
 * được cả những webhook mang chữ ký sai hoặc `ref_code` không tồn tại —
 * đúng ba kịch bản demo bắt buộc ở Mục 8.2 (chữ ký sai, lặp lại, phát lại).
 * Nếu `ref_code` là khóa ngoại NOT NULL thì chính webhook giả mạo cần lưu
 * lại làm bằng chứng lại là cái không ghi xuống được. Đối soát ra đúng
 * `payment_intent`/`settlement` nào là việc của tầng service khi xử lý.
 *
 * `idempotency_key` là chốt chặn của QT-12: webhook gửi lại cùng khóa chỉ
 * được xử lý một lần.
 */
export class CreateWebhookEvents1757700014000 implements MigrationInterface {
  name = 'CreateWebhookEvents1757700014000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "webhook_events" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "idempotency_key" varchar(128) NOT NULL,
        "ref_code" varchar(64) NOT NULL,
        "raw_payload" jsonb NOT NULL,
        "signature" varchar(255) NOT NULL,
        "received_at" timestamptz NOT NULL DEFAULT now(),
        "processed_at" timestamptz,
        CONSTRAINT "PK_webhook_events" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_webhook_events_idempotency_key" UNIQUE ("idempotency_key")
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_webhook_events_ref_code" ON "webhook_events" ("ref_code")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "webhook_events"`);
  }
}
