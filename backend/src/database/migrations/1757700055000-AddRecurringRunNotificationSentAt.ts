import { MigrationInterface, QueryRunner } from 'typeorm';

export class AddRecurringRunNotificationSentAt1757700055000 implements MigrationInterface {
  name = 'AddRecurringRunNotificationSentAt1757700055000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "recurring_runs" ADD COLUMN "notification_sent_at" timestamptz`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "recurring_runs" DROP COLUMN "notification_sent_at"`);
  }
}
