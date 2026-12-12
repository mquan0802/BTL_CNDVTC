import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * eKYC EK-01 (docs: "Thiết kế eKYC khuôn mặt - UyTín", mục 3.5).
 *
 * - `users`: trạng thái xác minh, họ tên theo CCCD, HMAC số CCCD (không lưu số rõ) và ảnh chân dung
 *   tham chiếu đã mã hoá AES-256-GCM (để so khớp lại ở EK-02/EK-03).
 * - Index duy nhất trên `kyc_id_hmac`: một CCCD chỉ gắn một tài khoản đã xác minh, kể cả khi hai
 *   request chạy song song — chặn lập nhiều tài khoản để thổi điểm uy tín.
 * - `identity_verifications`: chỉ ghi thêm như `ledger_entries`; không FK tới `users` (giống
 *   `actor_user_id` của ledger) để xoá user test không vướng trigger.
 */
export class AddIdentityVerification1757700066000 implements MigrationInterface {
  name = 'AddIdentityVerification1757700066000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "users"
        ADD COLUMN "kyc_status" varchar(20) NOT NULL DEFAULT 'UNVERIFIED',
        ADD COLUMN "legal_name" varchar(100),
        ADD COLUMN "kyc_verified_at" timestamptz,
        ADD COLUMN "kyc_id_hmac" char(64),
        ADD COLUMN "face_reference_enc" bytea,
        ADD CONSTRAINT "CHK_users_kyc_status" CHECK ("kyc_status" IN ('UNVERIFIED', 'VERIFIED')),
        ADD CONSTRAINT "CHK_users_kyc_verified_fields" CHECK (
          ("kyc_status" = 'VERIFIED') = ("kyc_id_hmac" IS NOT NULL AND "legal_name" IS NOT NULL AND "kyc_verified_at" IS NOT NULL)
        )
    `);
    await queryRunner.query(`CREATE UNIQUE INDEX "UQ_users_kyc_id_hmac" ON "users" ("kyc_id_hmac")`);

    await queryRunner.query(`
      CREATE TABLE "identity_verifications" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "kind" varchar(20) NOT NULL,
        "result" varchar(20) NOT NULL,
        "reject_reason" varchar(50),
        "provider" varchar(30) NOT NULL,
        "provider_ref" varchar(100),
        "consent_version" varchar(20),
        "id_number_hmac" char(64),
        "face_match_score" numeric(5, 4),
        "liveness_score" numeric(5, 4),
        "event_hash" char(64) NOT NULL,
        "created_at" timestamptz NOT NULL,
        CONSTRAINT "CHK_identity_verifications_kind" CHECK ("kind" IN ('ONBOARDING', 'REVOKED')),
        CONSTRAINT "CHK_identity_verifications_result" CHECK ("result" IN ('PASSED', 'REJECTED')),
        CONSTRAINT "CHK_identity_verifications_reason" CHECK (("result" = 'REJECTED') = ("reject_reason" IS NOT NULL))
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_identity_verifications_user_created" ON "identity_verifications" ("user_id", "created_at")`
    );
    await queryRunner.query(`
      CREATE FUNCTION reject_identity_verification_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'identity_verifications is append-only';
      END;
      $$ LANGUAGE plpgsql
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_identity_verifications_immutable"
      BEFORE UPDATE OR DELETE ON "identity_verifications"
      FOR EACH ROW EXECUTE FUNCTION reject_identity_verification_mutation()
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_identity_verifications_no_truncate"
      BEFORE TRUNCATE ON "identity_verifications"
      FOR EACH STATEMENT EXECUTE FUNCTION reject_identity_verification_mutation()
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "identity_verifications"`);
    await queryRunner.query(`DROP FUNCTION reject_identity_verification_mutation()`);
    await queryRunner.query(`DROP INDEX "UQ_users_kyc_id_hmac"`);
    await queryRunner.query(`
      ALTER TABLE "users"
        DROP CONSTRAINT "CHK_users_kyc_verified_fields",
        DROP CONSTRAINT "CHK_users_kyc_status",
        DROP COLUMN "face_reference_enc",
        DROP COLUMN "kyc_id_hmac",
        DROP COLUMN "kyc_verified_at",
        DROP COLUMN "legal_name",
        DROP COLUMN "kyc_status"
    `);
  }
}
