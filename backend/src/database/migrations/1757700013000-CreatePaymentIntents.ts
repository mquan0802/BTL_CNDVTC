import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Yêu cầu thanh toán sinh QR để đối soát webhook (Mục 5, Mục 9.2).
 *
 * Quan hệ với `settlements` là 1-1 (một thanh toán qua cổng có đúng một
 * intent) nên `settlement_id` mang ràng buộc `UNIQUE`, khác với các bảng
 * trước chỉ có khóa ngoại thường.
 */
export class CreatePaymentIntents1757700013000 implements MigrationInterface {
  name = 'CreatePaymentIntents1757700013000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "payment_intents" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "settlement_id" uuid NOT NULL,
        "ref_code" varchar(64) NOT NULL,
        "qr_payload" text NOT NULL,
        "expires_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_payment_intents" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_payment_intents_settlement" UNIQUE ("settlement_id"),
        CONSTRAINT "UQ_payment_intents_ref_code" UNIQUE ("ref_code"),
        CONSTRAINT "FK_payment_intents_settlement" FOREIGN KEY ("settlement_id")
          REFERENCES "settlements" ("id") ON DELETE RESTRICT
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "payment_intents"`);
  }
}
