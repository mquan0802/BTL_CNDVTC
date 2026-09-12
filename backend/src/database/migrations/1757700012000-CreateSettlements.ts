import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Một lần chuyển tiền giữa hai thành viên (Mục 5, Mục 7.5).
 *
 * `payer_member_id`/`payee_member_id` trỏ tới `group_members`, không tới
 * `users` — đúng nguyên tắc Mục 5, và cần thiết vì `settlements.group_id`
 * mới xác định thanh toán thuộc nhóm nào.
 *
 * `status` gồm cả `PENDING` (dùng chung cho yêu cầu thanh toán do chủ nợ
 * tạo, Mục 7.5) lẫn `AWAITING_CONFIRMATION` (đường thủ công: người trả đã
 * bấm "Tôi đã chuyển", chờ người nhận xác nhận, Mục 7.5) — không cần thực
 * thể hay trạng thái nào khác ngoài những gì đặc tả đã liệt kê.
 *
 * Index duy nhất một phần chặn **mỗi cặp thành viên** (không phân biệt
 * chiều) có tối đa một yêu cầu `PENDING` (QT-18) — dùng `LEAST/GREATEST`
 * như `friend_requests` vì lý do giống hệt nhau.
 */
export class CreateSettlements1757700012000 implements MigrationInterface {
  name = 'CreateSettlements1757700012000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "settlements" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "group_id" uuid NOT NULL,
        "payer_member_id" uuid NOT NULL,
        "payee_member_id" uuid NOT NULL,
        "amount" DECIMAL(20, 0) NOT NULL,
        "payment_method" varchar(20) NOT NULL,
        "status" varchar(20) NOT NULL DEFAULT 'PENDING',
        "created_by_member_id" uuid NOT NULL,
        "confirmed_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_settlements" PRIMARY KEY ("id"),
        CONSTRAINT "CHK_settlements_amount_non_negative" CHECK ("amount" >= 0),
        CONSTRAINT "CHK_settlements_not_self" CHECK ("payer_member_id" <> "payee_member_id"),
        CONSTRAINT "CHK_settlements_payment_method" CHECK (
          "payment_method" IN ('MANUAL', 'GATEWAY')
        ),
        CONSTRAINT "CHK_settlements_status" CHECK (
          "status" IN ('PENDING', 'AWAITING_CONFIRMATION', 'COMPLETED', 'REJECTED', 'CANCELLED')
        ),
        CONSTRAINT "FK_settlements_group" FOREIGN KEY ("group_id")
          REFERENCES "groups" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_settlements_payer_member" FOREIGN KEY ("payer_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_settlements_payee_member" FOREIGN KEY ("payee_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT,
        CONSTRAINT "FK_settlements_created_by_member" FOREIGN KEY ("created_by_member_id")
          REFERENCES "group_members" ("id") ON DELETE RESTRICT
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_settlements_group_status" ON "settlements" ("group_id", "status")
    `);

    await queryRunner.query(`
      CREATE UNIQUE INDEX "UQ_settlements_pending_pair" ON "settlements" (
        "group_id", LEAST("payer_member_id", "payee_member_id"), GREATEST("payer_member_id", "payee_member_id")
      ) WHERE "status" = 'PENDING'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "settlements"`);
  }
}
