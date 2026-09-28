import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Yêu cầu vào nhóm gửi qua deep link, chờ trưởng nhóm duyệt — Mục 7.2, schema.md 4.20.
 * Index duy nhất một phần chặn một người có hai yêu cầu đang chờ cho cùng một nhóm.
 */
export class CreateGroupJoinRequests1757700021000 implements MigrationInterface {
  name = 'CreateGroupJoinRequests1757700021000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_join_requests" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "status" varchar(20) NOT NULL DEFAULT 'PENDING',
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "responded_at" timestamptz,
        "responded_by" uuid,
        CONSTRAINT "PK_group_join_requests" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_group_join_requests_status" CHECK ("status" IN ('PENDING', 'APPROVED', 'REJECTED')),
        CONSTRAINT "FK_group_join_requests_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_group_join_requests_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_group_join_requests_responded_by" FOREIGN KEY ("responded_by")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_group_join_requests_pending" ON "group_join_requests" ("group_id", "user_id")
      WHERE "status" = 'PENDING'
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_group_join_requests_group_status" ON "group_join_requests" ("group_id", "status")`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_join_requests"`);
  }
}
