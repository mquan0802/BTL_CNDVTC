import { Injectable } from '@nestjs/common';
import { BalanceChecker } from '../interfaces/balance-checker.interface';

/**
 * TODO(G1-5): thay bằng cài đặt thật khi module `balances` xong — cài đặt
 * này luôn coi số dư hợp lệ nên KHÔNG được dùng sau khi G1-5 hoàn thành.
 */
@Injectable()
export class NoopBalanceChecker implements BalanceChecker {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  async assertAllZero(_groupId: string): Promise<void> {}
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  async assertMemberZero(_groupId: string, _memberId: string): Promise<void> {}
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  getBalances(_groupId: string): Promise<Record<string, string>> {
    return Promise.resolve({});
  }
}
