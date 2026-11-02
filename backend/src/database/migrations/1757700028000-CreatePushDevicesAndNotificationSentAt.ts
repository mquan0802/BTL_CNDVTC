import { MigrationInterface, QueryRunner } from 'typeorm';

export class CreatePushDevicesAndNotificationSentAt1757700028000 implements MigrationInterface {
  name = 'CreatePushDevicesAndNotificationSentAt1757700028000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "push_devices" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "token" varchar(1024) NOT NULL,
        "platform" varchar(10) NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_push_devices" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_push_devices_token" UNIQUE ("token"),
        CONSTRAINT "CHK_push_devices_platform" CHECK ("platform" IN ('ANDROID', 'IOS', 'WEB')),
        CONSTRAINT "FK_push_devices_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);
    await queryRunner.query(`CREATE INDEX "IDX_push_devices_user_id" ON "push_devices" ("user_id")`);
    await queryRunner.query(`ALTER TABLE "recurring_runs" ADD COLUMN "notification_sent_at" timestamptz`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "recurring_runs" DROP COLUMN "notification_sent_at"`);
    await queryRunner.query(`DROP INDEX "IDX_push_devices_user_id"`);
    await queryRunner.query(`DROP TABLE "push_devices"`);
  }
}
