import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * eKYC EK-02: quét mặt xác nhận (step-up) trước thao tác nhạy cảm. Lần quét ghi vào `identity_verifications`
 * với `kind = 'STEP_UP'` và `purpose` (vd. `PAYOUT_CHANGE`). Thêm cột nullable không chạm dòng cũ nên trigger
 * chỉ-ghi-thêm không cản.
 */
export class AddIdentityStepUp1757700067000 implements MigrationInterface {
  name = 'AddIdentityStepUp1757700067000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "identity_verifications"
        ADD COLUMN "purpose" varchar(30),
        DROP CONSTRAINT "CHK_identity_verifications_kind",
        ADD CONSTRAINT "CHK_identity_verifications_kind" CHECK ("kind" IN ('ONBOARDING', 'STEP_UP', 'REVOKED')),
        ADD CONSTRAINT "CHK_identity_verifications_purpose" CHECK (("kind" = 'STEP_UP') = ("purpose" IS NOT NULL))
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    // Bảng chỉ ghi thêm nên không xoá được dòng STEP_UP; bỏ cột `purpose` khi đã có dòng đó là mất dữ liệu kiểm toán.
    const [{ count }] = (await queryRunner.query(
      `SELECT count(*)::int AS count FROM "identity_verifications" WHERE "kind" = 'STEP_UP'`
    )) as { count: number }[];
    if (count > 0) {
      throw new Error(
        `Không revert được: đã có ${count} dòng STEP_UP trong identity_verifications (bảng chỉ ghi thêm)`
      );
    }
    await queryRunner.query(`
      ALTER TABLE "identity_verifications"
        DROP CONSTRAINT "CHK_identity_verifications_purpose",
        DROP CONSTRAINT "CHK_identity_verifications_kind",
        DROP COLUMN "purpose",
        ADD CONSTRAINT "CHK_identity_verifications_kind" CHECK ("kind" IN ('ONBOARDING', 'REVOKED'))
    `);
  }
}
