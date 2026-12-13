import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * eKYC EK-03: chia sẻ hồ sơ uy tín cho tổ chức tín dụng (thiết kế mục 5).
 *
 * - `lenders`: đối tác. Khoá API chỉ lưu SHA-256. Seed sẵn "Công ty Tài chính Demo" chưa có khoá; khoá đặt qua
 *   `PARTNER_DEMO_API_KEY` lúc khởi động.
 * - `credit_share_consents`: một yêu cầu xem hồ sơ và quyết định của người dùng. Trigger chỉ cho đổi
 *   PENDING → APPROVED/DECLINED một lần, và sau đó chỉ cho đặt `revoked_at` từ NULL sang có giá trị.
 * - `consent_events`: chỉ ghi thêm, gồm cả mỗi lần đối tác đọc hồ sơ (ACCESSED).
 */
export class CreateCreditSharing1757700068000 implements MigrationInterface {
  name = 'CreateCreditSharing1757700068000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "lenders" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "code" varchar(30) NOT NULL,
        "name" varchar(100) NOT NULL,
        "api_key_hash" char(64),
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "UQ_lenders_code" UNIQUE ("code"),
        CONSTRAINT "UQ_lenders_api_key_hash" UNIQUE ("api_key_hash")
      )
    `);
    await queryRunner.query(`INSERT INTO "lenders" ("code", "name") VALUES ('DEMO_FINANCE', 'Công ty Tài chính Demo')`);

    await queryRunner.query(`
      CREATE TABLE "credit_share_consents" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL REFERENCES "users" ("id") ON DELETE CASCADE,
        "lender_id" uuid NOT NULL REFERENCES "lenders" ("id"),
        "scope" varchar(30) NOT NULL,
        "purpose" varchar(300) NOT NULL,
        "duration_days" smallint NOT NULL,
        "status" varchar(20) NOT NULL DEFAULT 'PENDING',
        "consent_text_version" varchar(20),
        "decided_at" timestamptz,
        "expires_at" timestamptz,
        "step_up_verification_id" uuid,
        "consent_hash" char(64),
        "revoked_at" timestamptz,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "CHK_credit_share_consents_scope" CHECK ("scope" IN ('SCORE', 'SCORE_AND_HISTORY_12M')),
        CONSTRAINT "CHK_credit_share_consents_duration" CHECK ("duration_days" BETWEEN 1 AND 30),
        CONSTRAINT "CHK_credit_share_consents_status" CHECK ("status" IN ('PENDING', 'APPROVED', 'DECLINED')),
        CONSTRAINT "CHK_credit_share_consents_decided" CHECK (("status" = 'PENDING') = ("decided_at" IS NULL)),
        CONSTRAINT "CHK_credit_share_consents_approved" CHECK (
          ("status" = 'APPROVED') = ("consent_hash" IS NOT NULL AND "expires_at" IS NOT NULL
            AND "step_up_verification_id" IS NOT NULL AND "consent_text_version" IS NOT NULL)
        ),
        CONSTRAINT "CHK_credit_share_consents_revoked" CHECK ("revoked_at" IS NULL OR "status" = 'APPROVED')
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_credit_share_consents_user" ON "credit_share_consents" ("user_id", "created_at")`
    );
    await queryRunner.query(`
      CREATE FUNCTION guard_credit_share_consent_update() RETURNS trigger AS $$
      BEGIN
        IF OLD."status" = 'PENDING' AND NEW."status" <> 'PENDING' AND NEW."revoked_at" IS NULL
           AND (NEW."id", NEW."user_id", NEW."lender_id", NEW."scope", NEW."purpose", NEW."duration_days", NEW."created_at")
             IS NOT DISTINCT FROM
               (OLD."id", OLD."user_id", OLD."lender_id", OLD."scope", OLD."purpose", OLD."duration_days", OLD."created_at")
        THEN
          RETURN NEW;
        END IF;
        IF OLD."status" = 'APPROVED' AND OLD."revoked_at" IS NULL AND NEW."revoked_at" IS NOT NULL
           AND (to_jsonb(NEW) - 'revoked_at') = (to_jsonb(OLD) - 'revoked_at')
        THEN
          RETURN NEW;
        END IF;
        RAISE EXCEPTION 'credit_share_consents: only PENDING -> decision, then revoked_at NULL -> value';
      END;
      $$ LANGUAGE plpgsql
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_credit_share_consents_guard"
      BEFORE UPDATE ON "credit_share_consents"
      FOR EACH ROW EXECUTE FUNCTION guard_credit_share_consent_update()
    `);

    await queryRunner.query(`
      CREATE TABLE "consent_events" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "consent_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "lender_id" uuid NOT NULL,
        "type" varchar(20) NOT NULL,
        "event_hash" char(64) NOT NULL,
        "created_at" timestamptz NOT NULL,
        CONSTRAINT "CHK_consent_events_type"
          CHECK ("type" IN ('REQUESTED', 'APPROVED', 'DECLINED', 'REVOKED', 'ACCESSED'))
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_consent_events_consent" ON "consent_events" ("consent_id", "created_at")`
    );
    await queryRunner.query(`
      CREATE FUNCTION reject_consent_event_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'consent_events is append-only';
      END;
      $$ LANGUAGE plpgsql
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_consent_events_immutable"
      BEFORE UPDATE OR DELETE ON "consent_events"
      FOR EACH ROW EXECUTE FUNCTION reject_consent_event_mutation()
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_consent_events_no_truncate"
      BEFORE TRUNCATE ON "consent_events"
      FOR EACH STATEMENT EXECUTE FUNCTION reject_consent_event_mutation()
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "consent_events"`);
    await queryRunner.query(`DROP FUNCTION reject_consent_event_mutation()`);
    await queryRunner.query(`DROP TABLE "credit_share_consents"`);
    await queryRunner.query(`DROP FUNCTION guard_credit_share_consent_update()`);
    await queryRunner.query(`DROP TABLE "lenders"`);
  }
}
