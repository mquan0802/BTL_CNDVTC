import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { createIntegrationModule, eventually, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { OfflineDiscardDto, OfflineDiscardReason } from './dto/offline-discard.dto';
import { ExpenseEntity } from './entities/expense.entity';
import { IdempotencyKeyEntity } from './entities/idempotency-key.entity';
import { ExpensesService } from './expenses.service';

describe('Sửa/xóa khoản chi từ hàng đợi ngoại tuyến (G3-8) — Postgres thật', () => {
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

  async function setup() {
    const g = await seedGroup(ds, 2);
    const e = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: g.memberIds[0],
      participantMemberIds: g.memberIds,
      amount: '90000'
    });
    return { ...g, expenseId: e.id, key: randomUUID() };
  }

  const countKeys = (key: string) => ds.getRepository(IdempotencyKeyEntity).count({ where: { key } });
  const countLedger = (expenseId: string, action: LedgerEntryType) =>
    ds.getRepository(LedgerEntryEntity).count({ where: { targetId: expenseId, action } });
  const versionOf = async (id: string) => (await ds.getRepository(ExpenseEntity).findOneByOrFail({ id })).version;
  const settle = () => new Promise((resolve) => setTimeout(resolve, 500));

  describe('PATCH', () => {
    it('cùng khóa hai lần → ghi một lần; lần hai trả trạng thái hiện tại dù version đã cũ', async () => {
      const ctx = await setup();
      const first = await expenses.updateExpenseOnce(
        ctx.expenseId,
        ctx.userIds[0],
        { version: 1, title: 'A' },
        ctx.key
      );
      const second = await expenses.updateExpenseOnce(
        ctx.expenseId,
        ctx.userIds[0],
        { version: 1, title: 'A' },
        ctx.key
      );

      expect(first.version).toBe(2);
      expect(second).toMatchObject({ version: 2, title: 'A' });
      expect(await versionOf(ctx.expenseId)).toBe(2);
      await eventually(async () => expect(await countLedger(ctx.expenseId, LedgerEntryType.EXPENSE_UPDATED)).toBe(1));
      await settle();
      expect(await countLedger(ctx.expenseId, LedgerEntryType.EXPENSE_UPDATED)).toBe(1);
    });

    it('hai request song song cùng khóa → một lần ghi, cả hai thành công', async () => {
      const ctx = await setup();
      const [a, b] = await Promise.all([
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' }, ctx.key),
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' }, ctx.key)
      ]);

      expect([a.version, b.version]).toEqual([2, 2]);
      expect(await versionOf(ctx.expenseId)).toBe(2);
      expect(await countKeys(ctx.key)).toBe(1);
    });

    it('bị từ chối (VERSION_CONFLICT) không để lại khóa; gửi lại cùng khóa với version đúng thì ghi được', async () => {
      const ctx = await setup();
      await expect(
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 9, title: 'X' }, ctx.key)
      ).rejects.toMatchObject({ errorCode: 'VERSION_CONFLICT' });
      expect(await countKeys(ctx.key)).toBe(0);

      const ok = await expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'X' }, ctx.key);
      expect(ok.title).toBe('X');
    });

    it('khóa của người dùng khác → 409 IDEMPOTENCY_KEY_REUSED', async () => {
      const ctx = await setup();
      await expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' }, ctx.key);

      await expect(
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[1], { version: 2, title: 'B' }, ctx.key)
      ).rejects.toMatchObject({ errorCode: 'IDEMPOTENCY_KEY_REUSED' });
    });

    it('khóa dài quá 128 ký tự → INVALID_IDEMPOTENCY_KEY', async () => {
      const ctx = await setup();
      await expect(
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' }, 'x'.repeat(129))
      ).rejects.toMatchObject({ errorCode: 'INVALID_IDEMPOTENCY_KEY' });
    });

    it('không gửi khóa → như cũ: gửi lại version cũ thì 409', async () => {
      const ctx = await setup();
      await expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' });
      await expect(
        expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' })
      ).rejects.toMatchObject({ errorCode: 'VERSION_CONFLICT' });
    });
  });

  describe('DELETE', () => {
    it('cùng khóa hai lần → thành công cả hai, một dòng nhật ký xóa', async () => {
      const ctx = await setup();
      await expenses.deleteExpenseOnce(ctx.expenseId, ctx.userIds[0], ctx.key);
      await expenses.deleteExpenseOnce(ctx.expenseId, ctx.userIds[0], ctx.key);

      await eventually(async () => expect(await countLedger(ctx.expenseId, LedgerEntryType.EXPENSE_DELETED)).toBe(1));
      await settle();
      expect(await countLedger(ctx.expenseId, LedgerEntryType.EXPENSE_DELETED)).toBe(1);
    });

    it('khoản LOCKED → EXPENSE_LOCKED, không để lại khóa', async () => {
      const ctx = await setup();
      await expenses.lockAllActiveExpenses(ctx.groupId);

      await expect(expenses.deleteExpenseOnce(ctx.expenseId, ctx.userIds[0], ctx.key)).rejects.toMatchObject({
        errorCode: 'EXPENSE_LOCKED'
      });
      expect(await countKeys(ctx.key)).toBe(0);
    });

    it('khóa đã dùng cho PATCH không dùng lại được cho DELETE → 409', async () => {
      const ctx = await setup();
      await expenses.updateExpenseOnce(ctx.expenseId, ctx.userIds[0], { version: 1, title: 'A' }, ctx.key);
      await expect(expenses.deleteExpenseOnce(ctx.expenseId, ctx.userIds[0], ctx.key)).rejects.toMatchObject({
        errorCode: 'IDEMPOTENCY_KEY_REUSED'
      });
    });
  });
  describe('offline-discards', () => {
    const dto = (): OfflineDiscardDto => ({
      op: 'UPDATE',
      reason: OfflineDiscardReason.SUPERSEDED,
      clientTimestamp: '2026-11-11T01:02:03.000Z',
      changes: { title: 'Bản ngoại tuyến' }
    });

    it('cùng khóa hai lần → đúng một dòng nhật ký, đủ nội dung thay đổi bị bỏ', async () => {
      const ctx = await setup();
      await expenses.recordOfflineDiscardOnce(ctx.expenseId, ctx.userIds[0], dto(), ctx.key);
      await expenses.recordOfflineDiscardOnce(ctx.expenseId, ctx.userIds[0], dto(), ctx.key);

      const rows = await ds.getRepository(LedgerEntryEntity).find({
        where: { targetId: ctx.expenseId, action: LedgerEntryType.EXPENSE_OFFLINE_CHANGE_DISCARDED }
      });
      expect(rows).toHaveLength(1);
      expect(rows[0].afterData).toEqual({
        op: 'UPDATE',
        reason: 'SUPERSEDED',
        clientTimestamp: '2026-11-11T01:02:03.000Z',
        changes: { title: 'Bản ngoại tuyến' }
      });
    });

    it('người không phải người tạo → 403 NOT_CREATOR', async () => {
      const ctx = await setup();
      await expect(
        expenses.recordOfflineDiscardOnce(ctx.expenseId, ctx.userIds[1], dto(), ctx.key)
      ).rejects.toMatchObject({ errorCode: 'NOT_CREATOR' });
    });

    it('thiếu khóa → INVALID_IDEMPOTENCY_KEY', async () => {
      const ctx = await setup();
      await expect(expenses.recordOfflineDiscardOnce(ctx.expenseId, ctx.userIds[0], dto())).rejects.toMatchObject({
        errorCode: 'INVALID_IDEMPOTENCY_KEY'
      });
    });
  });
});
