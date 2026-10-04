import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Gán số cho dữ liệu có sẵn: khoản chi và thanh toán của mỗi nhóm chung một dãy,
 * sắp theo created_at. Export để kiểm thử tích hợp chạy lại được đúng câu này.
 */
export const BACKFILL_REVISIONS_SQL = `
  WITH all_rows AS (
    SELECT 'E' AS kind, id, group_id, created_at FROM expenses
    UNION ALL
    SELECT 'S' AS kind, id, group_id, created_at FROM settlements
  ), numbered AS (
    SELECT kind, id, group_id,
           ROW_NUMBER() OVER (PARTITION BY group_id ORDER BY created_at, kind, id) AS rn
    FROM all_rows
  ), upd_expenses AS (
    UPDATE expenses e SET revision = n.rn FROM numbered n WHERE n.kind = 'E' AND n.id = e.id RETURNING 1
  ), upd_settlements AS (
    UPDATE settlements s SET revision = n.rn FROM numbered n WHERE n.kind = 'S' AND n.id = s.id RETURNING 1
  )
  UPDATE groups g SET revision = m.max_rn
  FROM (SELECT group_id, MAX(rn) AS max_rn FROM numbered GROUP BY group_id) m
  WHERE m.group_id = g.id
`;

/**
 * Bộ đếm thay đổi của nhóm (G3-6). Trigger cấp số trong lúc dòng `groups` bị khóa
 * tới khi commit, nên số tăng đúng theo thứ tự commit — khác `updated_at` (= thời
 * điểm transaction bắt đầu), vốn làm client bỏ sót thay đổi commit muộn.
 * Thứ tự trong up(): thêm cột → gán số dữ liệu cũ → tạo trigger (tạo trigger trước
 * thì chính lệnh gán số sẽ kích hoạt trigger và đánh số chồng lên).
 */
export class AddGroupRevision1757700025000 implements MigrationInterface {
  name = 'AddGroupRevision1757700025000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "groups" ADD "revision" bigint NOT NULL DEFAULT 0`);
    await queryRunner.query(`ALTER TABLE "expenses" ADD "revision" bigint NOT NULL DEFAULT 0`);
    await queryRunner.query(`ALTER TABLE "settlements" ADD "revision" bigint NOT NULL DEFAULT 0`);
    await queryRunner.query(`CREATE INDEX "IDX_expenses_group_revision" ON "expenses" ("group_id", "revision")`);
    await queryRunner.query(`CREATE INDEX "IDX_settlements_group_revision" ON "settlements" ("group_id", "revision")`);

    await queryRunner.query(BACKFILL_REVISIONS_SQL);

    await queryRunner.query(`
      CREATE FUNCTION bump_group_revision() RETURNS trigger AS $$
      BEGIN
        UPDATE groups SET revision = revision + 1 WHERE id = NEW.group_id RETURNING revision INTO NEW.revision;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql
    `);
    await queryRunner.query(`
      CREATE TRIGGER trg_expenses_revision BEFORE INSERT OR UPDATE ON expenses
      FOR EACH ROW EXECUTE FUNCTION bump_group_revision()
    `);
    await queryRunner.query(`
      CREATE TRIGGER trg_settlements_revision BEFORE INSERT OR UPDATE ON settlements
      FOR EACH ROW EXECUTE FUNCTION bump_group_revision()
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TRIGGER trg_settlements_revision ON settlements`);
    await queryRunner.query(`DROP TRIGGER trg_expenses_revision ON expenses`);
    await queryRunner.query(`DROP FUNCTION bump_group_revision()`);
    await queryRunner.query(`DROP INDEX "IDX_settlements_group_revision"`);
    await queryRunner.query(`DROP INDEX "IDX_expenses_group_revision"`);
    await queryRunner.query(`ALTER TABLE "settlements" DROP COLUMN "revision"`);
    await queryRunner.query(`ALTER TABLE "expenses" DROP COLUMN "revision"`);
    await queryRunner.query(`ALTER TABLE "groups" DROP COLUMN "revision"`);
  }
}
