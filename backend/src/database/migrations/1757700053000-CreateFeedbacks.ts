import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Phản hồi và đánh giá của người dùng (spec 2026-11-08-feedback-design).
 * `created_at` là `timestamptz(3)` vì cursor phân trang đi qua `Date` của JS — xem CreateNotifications.
 * Nhãn lưu ở `text[]`; giá trị hợp lệ do DTO kiểm theo `contracts/feedback-tags.json`, không CHECK trong DB
 * để thêm nhãn không cần migration.
 */
export class CreateFeedbacks1757700053000 implements MigrationInterface {
  name = 'CreateFeedbacks1757700053000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "feedbacks" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "rating" smallint NOT NULL,
        "tags" text[] NOT NULL DEFAULT '{}',
        "message" varchar(1000),
        "created_at" timestamptz(3) NOT NULL DEFAULT now(),
        CONSTRAINT "PK_feedbacks" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_feedbacks_rating" CHECK ("rating" BETWEEN 1 AND 5),
        CONSTRAINT "FK_feedbacks_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);
    await queryRunner.query(`CREATE INDEX "IDX_feedbacks_created" ON "feedbacks" ("created_at" DESC, "id" DESC)`);
    await queryRunner.query(
      `CREATE INDEX "IDX_feedbacks_rating_created" ON "feedbacks" ("rating", "created_at" DESC, "id" DESC)`
    );
    await queryRunner.query(`CREATE INDEX "IDX_feedbacks_tags" ON "feedbacks" USING GIN ("tags")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "feedbacks"`);
  }
}
