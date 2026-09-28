import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Bổ sung cột `currency_code` (Mã tiền tệ ISO 4217, mặc định 'VND')
 * vào các bảng: `groups`, `expenses`, `settlements`, `recurring_rules`.
 */
export class AddCurrencyCodeToTables1757700018000 implements MigrationInterface {
  name = 'AddCurrencyCodeToTables1757700018000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "groups"
      ADD COLUMN "currency_code" varchar(3) NOT NULL DEFAULT 'VND'
    `);

    await queryRunner.query(`
      ALTER TABLE "expenses"
      ADD COLUMN "currency_code" varchar(3) NOT NULL DEFAULT 'VND'
    `);

    await queryRunner.query(`
      ALTER TABLE "settlements"
      ADD COLUMN "currency_code" varchar(3) NOT NULL DEFAULT 'VND'
    `);

    await queryRunner.query(`
      ALTER TABLE "recurring_rules"
      ADD COLUMN "currency_code" varchar(3) NOT NULL DEFAULT 'VND'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE "recurring_rules" DROP COLUMN "currency_code"
    `);

    await queryRunner.query(`
      ALTER TABLE "settlements" DROP COLUMN "currency_code"
    `);

    await queryRunner.query(`
      ALTER TABLE "expenses" DROP COLUMN "currency_code"
    `);

    await queryRunner.query(`
      ALTER TABLE "groups" DROP COLUMN "currency_code"
    `);
  }
}
