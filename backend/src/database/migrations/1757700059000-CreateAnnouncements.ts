import { MigrationInterface, QueryRunner } from 'typeorm';

/** Thông báo hệ thống: nháp, hẹn giờ, đã gửi (spec 2026-11-12 Mục 4). */
export class CreateAnnouncements1757700059000 implements MigrationInterface {
  name = 'CreateAnnouncements1757700059000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "announcements" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "title" varchar(200) NOT NULL,
        "body" text NOT NULL,
        "status" varchar(16) NOT NULL DEFAULT 'DRAFT',
        "send_at" timestamptz,
        "sent_at" timestamptz,
        "pushed_count" int,
        "failed_count" int,
        "created_by" uuid NOT NULL REFERENCES "users"("id"),
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "CHK_announcements_status" CHECK ("status" IN ('DRAFT', 'SCHEDULED', 'SENT')),
        CONSTRAINT "CHK_announcements_send_at" CHECK ("status" = 'SENT' OR ("status" = 'SCHEDULED') = ("send_at" IS NOT NULL))
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_announcements_due" ON "announcements" ("send_at") WHERE "status" = 'SCHEDULED'`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "announcements"`);
  }
}
