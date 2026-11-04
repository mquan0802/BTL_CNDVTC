import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Một lần gửi một thông báo qua một kênh — đồng thời là HÀNG ĐỢI (spec cổng thông báo, Mục 6.5).
 * UNIQUE (notification_id, channel_key) chặn việc xếp hàng hai lần cho cùng một cặp.
 * Index một phần chỉ phủ dòng còn việc: bảng sẽ gần như toàn dòng SENT.
 */
export class CreateNotificationDeliveries1757700050000 implements MigrationInterface {
  name = 'CreateNotificationDeliveries1757700050000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_deliveries" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "notification_id" uuid NOT NULL,
        "channel_key" varchar(30) NOT NULL,
        "status" varchar(12) NOT NULL DEFAULT 'PENDING',
        "attempts" int NOT NULL DEFAULT 0,
        "next_attempt_at" timestamptz NOT NULL DEFAULT now(),
        "last_error" text,
        "sent_at" timestamptz,
        CONSTRAINT "PK_notification_deliveries" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_notification_deliveries_notification_channel" UNIQUE ("notification_id", "channel_key"),
        CONSTRAINT "CHK_notification_deliveries_status" CHECK (
          "status" IN ('PENDING', 'SENT', 'FAILED', 'EXPIRED', 'SKIPPED')
        ),
        CONSTRAINT "FK_notification_deliveries_notification" FOREIGN KEY ("notification_id")
          REFERENCES "notifications" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_notification_deliveries_channel" FOREIGN KEY ("channel_key")
          REFERENCES "notification_channels" ("key")
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_notification_deliveries_pending" ON "notification_deliveries" ("next_attempt_at")
      WHERE "status" = 'PENDING'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_deliveries"`);
  }
}
