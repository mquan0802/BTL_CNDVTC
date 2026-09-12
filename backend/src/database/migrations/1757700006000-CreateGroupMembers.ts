import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Tư cách thành viên của một người dùng trong một nhóm (Mục 5).
 *
 * Có `id` riêng, không dùng khóa chính ghép `(group_id, user_id)` — vì mọi
 * tính toán tài chính (EXPENSE, EXPENSE_SHARE, SETTLEMENT) tham chiếu tới
 * bản ghi này chứ không tham chiếu thẳng USER, nhờ đó người đã rời nhóm
 * vẫn giữ nguyên lịch sử (Mục 5, 7.12).
 *
 * `left_at IS NULL` nghĩa là thành viên đang hoạt động. Hai ràng buộc duy
 * nhất một phần dựa trên đó:
 * - một người chỉ có một tư cách thành viên **đang hoạt động** trong một
 *   nhóm (rời rồi được mời lại vẫn tạo dòng mới, không tái dùng dòng cũ);
 * - một nhóm chỉ có đúng một `OWNER` đang hoạt động tại một thời điểm
 *   (QT-20, Mục 7.12 — chuyển quyền là UPDATE hai dòng trong một transaction).
 */
export class CreateGroupMembers1757700006000 implements MigrationInterface {
  name = 'CreateGroupMembers1757700006000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "group_members" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "role" varchar(20) NOT NULL DEFAULT 'MEMBER',
        "joined_at" timestamptz NOT NULL DEFAULT now(),
        "left_at" timestamptz,
        CONSTRAINT "PK_group_members" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_group_members_role" CHECK ("role" IN ('OWNER', 'MEMBER')),
        CONSTRAINT "FK_group_members_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_group_members_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_group_members_active" ON "group_members" ("group_id", "user_id")
      WHERE "left_at" IS NULL
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_group_members_single_owner" ON "group_members" ("group_id")
      WHERE "role" = 'OWNER' AND "left_at" IS NULL
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_group_members_group_id" ON "group_members" ("group_id")
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_group_members_user_id" ON "group_members" ("user_id")
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "group_members"`);
  }
}
