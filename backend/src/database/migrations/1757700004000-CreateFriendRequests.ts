import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Lời mời kết bạn đang chờ hoặc đã xử lý (Mục 5, Mục 7.2).
 *
 * Chặn trùng lời mời **không phân biệt chiều** bằng index duy nhất trên
 * biểu thức `LEAST/GREATEST` — nếu không, "A mời B" và "B mời A" là hai
 * cặp cột khác nhau nên `UNIQUE` thường không bắt được.
 */
export class CreateFriendRequests1757700004000 implements MigrationInterface {
  name = 'CreateFriendRequests1757700004000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "friend_requests" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "sender_id" uuid NOT NULL,
        "receiver_id" uuid NOT NULL,
        "status" varchar(20) NOT NULL DEFAULT 'PENDING',
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "responded_at" timestamptz,
        CONSTRAINT "PK_friend_requests" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_friend_requests_not_self" CHECK ("sender_id" <> "receiver_id"),
        CONSTRAINT "CHK_friend_requests_status" CHECK (
          "status" IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELLED')
        ),
        CONSTRAINT "FK_friend_requests_sender" FOREIGN KEY ("sender_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_friend_requests_receiver" FOREIGN KEY ("receiver_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_friend_requests_pending_pair" ON "friend_requests" (
        LEAST("sender_id", "receiver_id"), GREATEST("sender_id", "receiver_id")
      ) WHERE "status" = 'PENDING'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "friend_requests"`);
  }
}
