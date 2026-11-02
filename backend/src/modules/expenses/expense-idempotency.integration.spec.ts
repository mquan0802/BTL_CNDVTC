import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { createIntegrationModule, eventually, membershipOf, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto } from './dto/expense.dto';
import { ExpenseEntity } from './entities/expense.entity';
import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';
import { ExpensesService } from './expenses.service';

describe('Idempotency-Key khi tạo khoản chi (QT-23) — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  async function setup() {
    const g = await seedGroup(ds, 2);
    const dto = {
      title: 'Ăn trưa',
      amount: '90000',
      paidByMemberId: g.memberIds[0],
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants: g.memberIds }
    } as CreateExpenseDto;
    return { ...g, dto, key: randomUUID() };
  }

  const countExpenses = (groupId: string) => ds.getRepository(ExpenseEntity).count({ where: { groupId } });
  const countKeys = (key: string) => ds.getRepository(IdempotencyKeyEntity).count({ where: { key } });
  const countCreatedLedger = (expenseId: string) =>
    ds
      .getRepository(LedgerEntryEntity)
      .count({ where: { targetId: expenseId, action: LedgerEntryType.EXPENSE_CREATED } });

  it('gửi cùng khóa hai lần → một khoản chi, hai lần trả cùng id', async () => {
    const ctx = await setup();
    const first = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    const second = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);

    expect(second.id).toBe(first.id);
    expect(second.amount).toBe('90000');
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it('hai request song song cùng khóa → một khoản chi, một dòng khóa, không có phần chia rác', async () => {
    const ctx = await setup();
    const [a, b] = await Promise.all([
      expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key),
      expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key)
    ]);

    expect(a.id).toBe(b.id);
    expect(await countExpenses(ctx.groupId)).toBe(1);
    expect(await countKeys(ctx.key)).toBe(1);
    const [shares] = await ds.query<{ n: string }[]>(
      `SELECT count(*)::text AS n FROM expense_shares s JOIN expenses e ON e.id = s.expense_id WHERE e.group_id = $1`,
      [ctx.groupId]
    );
    expect(shares.n).toBe('2');
  });

  it('gửi lại cùng khóa không ghi nhật ký lần hai', async () => {
    const ctx = await setup();
    const first = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);

    await eventually(async () => expect(await countCreatedLedger(first.id)).toBe(1));
    await new Promise((resolve) => setTimeout(resolve, 500));
    expect(await countCreatedLedger(first.id)).toBe(1);
  });

  it('nhật ký khoản chi lưu đủ mô tả và ảnh hóa đơn', async () => {
    const ctx = await setup();
    const expense = await expenses.createExpenseOnce(
      ctx.groupId,
      ctx.userIds[0],
      { ...ctx.dto, description: 'Mô tả chi tiết', receiptUrl: 'https://example.com/receipt.png' },
      ctx.key
    );

    await eventually(async () => {
      const entry = await ds.getRepository(LedgerEntryEntity).findOneByOrFail({
        targetId: expense.id,
        action: LedgerEntryType.EXPENSE_CREATED
      });
      expect(entry.afterData).toEqual(
        expect.objectContaining({
          description: 'Mô tả chi tiết',
          receiptUrl: 'https://example.com/receipt.png'
        })
      );
    });
  });

  it('khóa đã thuộc người dùng khác → 409 IDEMPOTENCY_KEY_REUSED', async () => {
    const ctx = await setup();
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    const other = { ...ctx.dto, paidByMemberId: ctx.memberIds[1] };

    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[1], other, ctx.key)).rejects.toMatchObject({
      errorCode: 'IDEMPOTENCY_KEY_REUSED'
    });
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it('không replay khoản chi qua group khác dù cùng tài khoản gọi lại khóa', async () => {
    const ctx = await setup();
    const otherGroup = await seedGroup(ds, 2);
    const [membership] = await ds.query<{ id: string }[]>(
      `INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'MEMBER') RETURNING id`,
      [otherGroup.groupId, ctx.userIds[0]]
    );
    expect(membership.id).toBeDefined();

    const original = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    await expect(
      expenses.createExpenseOnce(otherGroup.groupId, ctx.userIds[0], ctx.dto, ctx.key)
    ).rejects.toMatchObject({ errorCode: 'IDEMPOTENCY_KEY_REUSED' });
    expect(await countExpenses(otherGroup.groupId)).toBe(0);
    expect(original.id).toBeDefined();
  });

  it('không replay nếu tài khoản đã mất membership ở group của khoản chi cũ', async () => {
    const ctx = await setup();
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    const membership = await membershipOf(ds, ctx.groupId, ctx.userIds[0]);
    await ds.query(`DELETE FROM group_members WHERE id = $1`, [membership.id]);

    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key)).rejects.toMatchObject({
      errorCode: 'EXPENSE_NOT_FOUND'
    });
  });

  it('không gửi khóa → hành vi như cũ: gửi hai lần ra hai khoản chi', async () => {
    const ctx = await setup();
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto);
    await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto);
    expect(await countExpenses(ctx.groupId)).toBe(2);
  });

  it('bị từ chối (GROUP_ARCHIVED) thì không để lại dòng khóa; gửi lại cùng khóa sau đó tạo được', async () => {
    const ctx = await setup();
    jest
      .spyOn(moduleRef.get(GroupsService), 'assertGroupWritable')
      .mockRejectedValueOnce(new BusinessException('GROUP_ARCHIVED', 'Nhóm đã lưu trữ, không thể chỉnh sửa'));

    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key)).rejects.toMatchObject({
      errorCode: 'GROUP_ARCHIVED'
    });
    expect(await countKeys(ctx.key)).toBe(0);

    const created = await expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, ctx.key);
    expect(created.id).toBeDefined();
    expect(await countExpenses(ctx.groupId)).toBe(1);
  });

  it.each(['', 'x'.repeat(129)])('khóa sai độ dài (%#) → 400 INVALID_IDEMPOTENCY_KEY', async (key) => {
    const ctx = await setup();
    await expect(expenses.createExpenseOnce(ctx.groupId, ctx.userIds[0], ctx.dto, key)).rejects.toMatchObject({
      errorCode: 'INVALID_IDEMPOTENCY_KEY'
    });
  });
});
