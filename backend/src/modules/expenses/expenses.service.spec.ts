import { IsMoneyStringConstraint } from './dto/expense.dto';
import { ExpenseEntity } from './entities/expense.entity';
import { ExpensesService } from './expenses.service';

jest.mock('typeorm-transactional', () => ({ Transactional: () => jest.fn() }));

it('IsMoneyStringConstraint: tối đa 15 chữ số (số dài hơn làm tràn decimal → 500)', () => {
  const c = new IsMoneyStringConstraint();
  expect(c.validate('999999999999999')).toBe(true);
  expect(c.validate('1000000000000000')).toBe(false);
});

describe('ExpensesService — khoản chi có thành viên đã rời nhóm', () => {
  // Người chia 'member-left' đã rời nhóm (số dư của họ đã chốt về 0 lúc rời).
  function build() {
    const expense = Object.assign(new ExpenseEntity(), {
      id: 'exp-1',
      groupId: 'g-1',
      createdBy: 'user-1',
      paidByMemberId: 'member-1',
      amount: '100000',
      splitType: 'EQUAL',
      status: 'ACTIVE',
      version: 1,
      spentAt: new Date('2026-11-01T00:00:00Z'),
      createdAt: new Date('2026-11-01T00:00:00Z'),
      updatedAt: new Date('2026-11-01T00:00:00Z')
    });
    const expenseRepo = { findOne: jest.fn().mockResolvedValue(expense), save: jest.fn((e: ExpenseEntity) => e) };
    const shareRepo = {
      find: jest.fn().mockResolvedValue([
        { expenseId: 'exp-1', groupMemberId: 'member-1', amount: '50000' },
        { expenseId: 'exp-1', groupMemberId: 'member-left', amount: '50000' }
      ]),
      delete: jest.fn()
    };
    const groupsService = {
      getMembership: jest.fn().mockResolvedValue({ id: 'member-1' }),
      assertGroupWritable: jest.fn().mockResolvedValue(undefined),
      getActiveMembers: jest.fn().mockResolvedValue([{ id: 'member-1' }, { id: 'member-2' }])
    };
    const service = new ExpensesService(
      expenseRepo as never,
      shareRepo as never,
      { find: jest.fn().mockResolvedValue([]) } as never,
      {} as never,
      {} as never,
      groupsService as never,
      { appendAfterCommit: jest.fn() } as never,
      { notifyAfterCommit: jest.fn() } as never
    );
    return { service, expenseRepo, shareRepo };
  }

  it('chặn xoá', async () => {
    const { service, expenseRepo } = build();
    await expect(service.deleteExpense('exp-1', 'user-1')).rejects.toMatchObject({
      errorCode: 'EXPENSE_INVOLVES_LEFT_MEMBER'
    });
    expect(expenseRepo.save).not.toHaveBeenCalled();
  });

  it('chặn sửa số tiền/cách chia, nhưng vẫn cho sửa tiêu đề', async () => {
    const { service, expenseRepo, shareRepo } = build();
    await expect(service.updateExpense('exp-1', 'user-1', { version: 1, amount: '200000' })).rejects.toMatchObject({
      errorCode: 'EXPENSE_INVOLVES_LEFT_MEMBER'
    });
    expect(shareRepo.delete).not.toHaveBeenCalled();

    await expect(service.updateExpense('exp-1', 'user-1', { version: 1, title: 'Ăn tối' })).resolves.toMatchObject({
      title: 'Ăn tối'
    });
    expect(expenseRepo.save).toHaveBeenCalledTimes(1);
  });
});
