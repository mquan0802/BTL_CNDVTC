import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Quan hệ bạn bè hai chiều đã được chấp nhận (Mục 5).
 *
 * Chuẩn hóa cặp bằng `user_low_id < user_high_id` (so sánh UUID có thứ tự)
 * để một quan hệ A-B chỉ có đúng một cách lưu, nhờ đó `UNIQUE` chặn được
 * việc lưu trùng "A kết bạn B" và "B kết bạn A" như hai dòng khác nhau.
 *
 * Xóa bạn (Mục 7.2) là xóa cứng dòng này — không ảnh hưởng tới nhóm chung
 * hay công nợ vì mọi tính toán tài chính tham chiếu `group_members`, không
 * tham chiếu `friendships`.
 */
export class CreateFriendships1757700003000 implements MigrationInterface {
  name = 'CreateFriendships1757700003000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "friendships" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_low_id" uuid NOT NULL,
        "user_high_id" uuid NOT NULL,
        "friend_date" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_friendships" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_friendships_pair" UNIQUE ("user_low_id", "user_high_id"),
        CONSTRAINT "CHK_friendships_order" CHECK ("user_low_id" < "user_high_id"),
        CONSTRAINT "FK_friendships_user_low" FOREIGN KEY ("user_low_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_friendships_user_high" FOREIGN KEY ("user_high_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "friendships"`);
  }
}
