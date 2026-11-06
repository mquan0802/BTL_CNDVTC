import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Cấu hình ngân hàng (spec cổng lắng nghe, Mục 2.1): thêm ngân hàng là thêm một dòng, không sửa
 * mã. `package_name` cố ý KHÔNG unique — kênh SMS của mọi ngân hàng đi chung app tin nhắn.
 * Không có thao tác xoá: tắt `enabled`. Không seed dòng nào: chưa có mẫu thông báo thật
 * (Phụ lục A), admin thêm sau khi hứng được mẫu.
 */
export class CreateBankRules1757700041000 implements MigrationInterface {
  name = 'CreateBankRules1757700041000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "bank_rules" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "code" varchar(20) NOT NULL,
        "label" varchar(100) NOT NULL,
        "channel" varchar(10) NOT NULL,
        "package_name" varchar(100) NOT NULL,
        "credit_amount_pattern" text NOT NULL,
        "debit_amount_pattern" text,
        "sample_text" text NOT NULL,
        "debit_sample_text" text,
        "enabled" boolean NOT NULL DEFAULT true,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_bank_rules" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_bank_rules_code" UNIQUE ("code"),
        CONSTRAINT "CHK_bank_rules_channel" CHECK ("channel" IN ('PUSH', 'SMS', 'EMAIL')),
        CONSTRAINT "CHK_bank_rules_debit_sample" CHECK ("debit_amount_pattern" IS NULL OR "debit_sample_text" IS NOT NULL)
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "bank_rules"`);
  }
}
