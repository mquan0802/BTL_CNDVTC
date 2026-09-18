import { NoopBalanceChecker } from './noop-balance-checker.provider';

describe('NoopBalanceChecker', () => {
  it('never throws — temporary stand-in until G1-5 replaces it', async () => {
    const checker = new NoopBalanceChecker();

    await expect(checker.assertAllZero('group-1')).resolves.toBeUndefined();
    await expect(checker.assertMemberZero('group-1', 'member-1')).resolves.toBeUndefined();
  });
});
