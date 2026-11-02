import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Mọi tiền tố mã tham chiếu từng dùng (REF_CODE_PREFIX). Đổi env thì mã cũ vẫn phải được nhận —
 * QR đã phát, tiền về muộn — nên không bao giờ xoá. Server tự ghi tiền tố hiện tại lúc khởi động.
 * Bảng chỉ vài dòng: đọc nó thay vì DISTINCT trên payment_intents (quét cả bảng khi lên hàng triệu).
 */
export class CreateRefCodePrefixes1757700045000 implements MigrationInterface {
  name = 'CreateRefCodePrefixes1757700045000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "ref_code_prefixes" (
        "prefix" varchar(5) NOT NULL,
        "first_used_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_ref_code_prefixes" PRIMARY KEY ("prefix"),
        CONSTRAINT "CHK_ref_code_prefixes_format" CHECK ("prefix" ~ '^[A-Z]{2,5}$')
      )
    `);
    // Gom một lần các tiền tố đã có (mã = tiền tố + 6 ký tự), lúc bảng payment_intents còn nhỏ.
    await queryRunner.query(`
      INSERT INTO "ref_code_prefixes" ("prefix")
      SELECT DISTINCT left("ref_code", length("ref_code") - 6) FROM "payment_intents"
      WHERE left("ref_code", length("ref_code") - 6) ~ '^[A-Z]{2,5}$'
      ON CONFLICT DO NOTHING
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "ref_code_prefixes"`);
  }
}
