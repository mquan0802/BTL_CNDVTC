import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { ExpenseCategoriesService } from './expense-categories.service';
import { ExpensesService } from './expenses.service';

describe('Danh mục khoản chi — kiểm thử tích hợp (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let categories: ExpenseCategoriesService;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [ExpenseCategoriesService] });
    ds = moduleRef.get(DataSource);
    categories = moduleRef.get(ExpenseCategoriesService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  it('tạo, liệt kê theo tên, chặn trùng tên trong nhóm nhưng cho trùng ở nhóm khác', async () => {
    const g1 = await seedGroup(ds, 1);
    const g2 = await seedGroup(ds, 1);

    await categories.create(g1.groupId, { name: 'Tiền nhà' });
    await categories.create(g1.groupId, { name: 'Ăn uống' });
    await expect(categories.create(g1.groupId, { name: 'Tiền nhà' })).rejects.toMatchObject({ status: 409 });
    await expect(categories.create(g2.groupId, { name: 'Tiền nhà' })).resolves.toMatchObject({ name: 'Tiền nhà' });

    expect((await categories.list(g1.groupId)).map((c) => c.name)).toEqual(['Ăn uống', 'Tiền nhà']);
  });

  it('đổi tên; trùng tên khác → 409; danh mục của nhóm khác → 404', async () => {
    const g1 = await seedGroup(ds, 1);
    const g2 = await seedGroup(ds, 1);
    const food = await categories.create(g1.groupId, { name: 'Ăn' });
    await categories.create(g1.groupId, { name: 'Điện' });

    await expect(categories.update(g1.groupId, food.id, { name: 'Ăn uống' })).resolves.toMatchObject({
      name: 'Ăn uống'
    });
    await expect(categories.update(g1.groupId, food.id, { name: 'Điện' })).rejects.toMatchObject({ status: 409 });
    await expect(categories.update(g2.groupId, food.id, { name: 'X' })).rejects.toMatchObject({ status: 404 });
    await expect(categories.remove(g2.groupId, food.id)).rejects.toMatchObject({ status: 404 });
  });

  it('xóa danh mục đang dùng → khoản chi về không danh mục và tăng revision để máy đồng bộ lại', async () => {
    const g = await seedGroup(ds, 2);
    const cat = await categories.create(g.groupId, { name: 'Đi lại' });
    const created = await seedExpense(expenses, {
      groupId: g.groupId,
      payerUserId: g.userIds[0],
      payerMemberId: g.memberIds[0],
      participantMemberIds: g.memberIds,
      amount: '100000'
    });
    await expenses.updateExpense(created.id, g.userIds[0], { version: created.version, category: cat.id });
    const [before] = await ds.query<{ revision: string; category_id: string }[]>(
      `SELECT revision, category_id FROM expenses WHERE id = $1`,
      [created.id]
    );
    expect(before.category_id).toBe(cat.id);

    await categories.remove(g.groupId, cat.id);

    const [after] = await ds.query<{ revision: string; category_id: string | null }[]>(
      `SELECT revision, category_id FROM expenses WHERE id = $1`,
      [created.id]
    );
    expect(after.category_id).toBeNull();
    expect(BigInt(after.revision)).toBeGreaterThan(BigInt(before.revision));
    expect(await categories.list(g.groupId)).toEqual([]);
  });
});
