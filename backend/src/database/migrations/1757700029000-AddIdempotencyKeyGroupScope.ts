import { MigrationInterface, QueryRunner } from 'typeorm';

export class AddIdempotencyKeyGroupScope1757700029000 implements MigrationInterface {
  name = 'AddIdempotencyKeyGroupScope1757700029000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "idempotency_keys" ADD "group_id" uuid`);
    await queryRunner.query(`
      UPDATE "idempotency_keys" AS idempotency
      SET "group_id" = expense."group_id"
      FROM "expenses" AS expense
      WHERE idempotency."target_type" = 'EXPENSE'
        AND idempotency."target_id" = expense."id"
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "idempotency_keys" DROP COLUMN "group_id"`);
  }
}
