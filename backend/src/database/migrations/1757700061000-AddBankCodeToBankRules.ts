import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Nối `bank_rules` với mã ngân hàng VietQR (`users.bank_code`): bộ chọn ngân hàng ở "Tài khoản nhận tiền"
 * chỉ hiện ngân hàng có quy tắc thông báo đang bật, vì chỉ những ngân hàng đó mới tự ghi nhận được tiền vào.
 * Cho phép NULL: dòng cũ (và dòng do test tích hợp chèn) chưa gắn ngân hàng thì đơn giản là không hiện.
 */
export class AddBankCodeToBankRules1757700061000 implements MigrationInterface {
  name = 'AddBankCodeToBankRules1757700061000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "bank_rules" ADD COLUMN "bank_code" varchar(20)`);
    await queryRunner.query(`UPDATE "bank_rules" SET "bank_code" = 'MB' WHERE "code" = 'MB_PUSH'`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`ALTER TABLE "bank_rules" DROP COLUMN "bank_code"`);
  }
}
