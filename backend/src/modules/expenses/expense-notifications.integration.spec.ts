import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { createIntegrationModule, eventually, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto } from './dto/expense.dto';
import { ExpensesService } from './expenses.service';

describe('Thông báo khi tạo và sửa khoản chi — tích hợp Postgres thật', () => {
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

  const dtoFor = (g: { memberIds: string[] }, paidBy: string): CreateExpenseDto =>
    ({
      title: 'Ăn trưa',
      amount: '90000',
      paidByMemberId: paidBy,
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants: g.memberIds }
    }) as CreateExpenseDto;

  const typesFor = async (userId: string): Promise<string[]> =>
    (
      await ds.query<{ type: string }[]>(`SELECT type FROM notifications WHERE user_id = $1 ORDER BY type`, [userId])
    ).map((row) => row.type);

  it('người tạo trả tiền: các thành viên còn lại nhận EXPENSE_CREATED, người tạo thì không', async () => {
    const g = await seedGroup(ds, 3);
    await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));

    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED']));
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED']);
    expect(await typesFor(g.userIds[0])).toEqual([]);
  });

  it('ghi hộ người khác trả: người trả nhận EXPENSE_PAID_BY_YOU và KHÔNG nhận thêm EXPENSE_CREATED', async () => {
    const g = await seedGroup(ds, 3);
    // user 0 nhập hộ, member 1 là người đã trả
    await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[1]));

    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_PAID_BY_YOU']));
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED']);
  });

  it('gửi lại cùng Idempotency-Key → KHÔNG thông báo lần hai (hàng đợi ngoại tuyến gửi lại không được nhân đôi thông báo)', async () => {
    const g = await seedGroup(ds, 2);
    const key = randomUUID();
    const dto = dtoFor(g, g.memberIds[0]);

    await expenses.createExpenseOnce(g.groupId, g.userIds[0], dto, key);
    await eventually(async () => expect(await typesFor(g.userIds[1])).toHaveLength(1));
    await expenses.createExpenseOnce(g.groupId, g.userIds[0], dto, key);
    await new Promise((resolve) => setTimeout(resolve, 300));

    expect(await typesFor(g.userIds[1])).toHaveLength(1);
  });

  it('sửa khoản chi → người tham gia (trừ người sửa) nhận EXPENSE_UPDATED', async () => {
    const g = await seedGroup(ds, 3);
    const created = await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));
    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED']));

    // khoản chi mới tạo có version = 1
    await expenses.updateExpense(created.id, g.userIds[0], { version: 1, title: 'Ăn tối' });

    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED', 'EXPENSE_UPDATED']));
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED', 'EXPENSE_UPDATED']);
    expect(await typesFor(g.userIds[0])).toEqual([]); // người sửa không tự nhận thông báo của mình
  });

  it('thông báo hỏng → khoản chi VẪN được tạo và trả về bình thường (nguyên tắc lõi)', async () => {
    jest.spyOn(NotificationsService.prototype, 'enqueue').mockRejectedValue(new Error('FCM sập'));
    const g = await seedGroup(ds, 2);

    const created = await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));

    expect(created.id).toBeDefined();
    const [{ n }] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM expenses WHERE group_id = $1`, [
      g.groupId
    ]);
    expect(n).toBe('1');
  });

  it('khoản chi bị từ chối (chia tiền sai) → không có thông báo nào', async () => {
    const g = await seedGroup(ds, 2);
    const bad = {
      ...dtoFor(g, g.memberIds[0]),
      split: { kind: 'EXACT', participants: [{ memberId: g.memberIds[0], amount: '1' }] }
    } as unknown as CreateExpenseDto;

    await expect(expenses.createExpense(g.groupId, g.userIds[0], bad)).rejects.toBeDefined();
    await new Promise((resolve) => setTimeout(resolve, 300));

    expect(await typesFor(g.userIds[1])).toEqual([]);
  });
});
