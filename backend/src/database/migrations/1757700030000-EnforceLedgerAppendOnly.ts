import { MigrationInterface, QueryRunner } from 'typeorm';

export class EnforceLedgerAppendOnly1757700030000 implements MigrationInterface {
  name = 'EnforceLedgerAppendOnly1757700030000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE FUNCTION reject_ledger_entry_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'ledger_entries is append-only';
      END;
      $$ LANGUAGE plpgsql
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_ledger_entries_immutable"
      BEFORE UPDATE OR DELETE ON "ledger_entries"
      FOR EACH ROW EXECUTE FUNCTION reject_ledger_entry_mutation()
    `);
    await queryRunner.query(`
      CREATE TRIGGER "TR_ledger_entries_no_truncate"
      BEFORE TRUNCATE ON "ledger_entries"
      FOR EACH STATEMENT EXECUTE FUNCTION reject_ledger_entry_mutation()
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TRIGGER "TR_ledger_entries_no_truncate" ON "ledger_entries"`);
    await queryRunner.query(`DROP TRIGGER "TR_ledger_entries_immutable" ON "ledger_entries"`);
    await queryRunner.query(`DROP FUNCTION reject_ledger_entry_mutation()`);
  }
}
