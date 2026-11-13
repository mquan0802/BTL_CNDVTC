import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { createIntegrationModule, purgeSeeded, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { BalancesService } from './balances.service';

describe('Bạn cần trả — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let balances: BalancesService;
  let expenses: ExpensesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    balances = moduleRef.get(BalancesService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  });

  async function group(memberCount: number) {
    const g = await seedGroup(ds, memberCount);
    seeded.groupIds.push(g.groupId);
    seeded.userIds.push(...g.userIds);
    return g;
  }

  async function join(groupId: string, userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'MEMBER') RETURNING id`,
      [groupId, userId]
    );
    return row.id;
  }

  it('gộp khoản mình nợ ở mọi nhóm; bỏ nhóm mình là chủ nợ và nhóm đã rời', async () => {
    // G1: A trả 300.000 chia đều A, B, X → X nợ A 100.000.
    const g1 = await group(3);
    const x = g1.userIds[2];
    await seedExpense(expenses, {
      groupId: g1.groupId,
      payerUserId: g1.userIds[0],
      payerMemberId: g1.memberIds[0],
      participantMemberIds: g1.memberIds,
      amount: '300000'
    });

    // G2: C trả 100.000 chia đều C, X → X nợ C 50.000.
    const g2 = await group(1);
    const xInG2 = await join(g2.groupId, x);
    await seedExpense(expenses, {
      groupId: g2.groupId,
      payerUserId: g2.userIds[0],
      payerMemberId: g2.memberIds[0],
      participantMemberIds: [g2.memberIds[0], xInG2],
      amount: '100000'
    });

    // G3: X trả 80.000 chia đều X, E → E nợ X; X không phải trả ai ở đây.
    const g3 = await group(1);
    const xInG3 = await join(g3.groupId, x);
    await seedExpense(expenses, {
      groupId: g3.groupId,
      payerUserId: x,
      payerMemberId: xInG3,
      participantMemberIds: [xInG3, g3.memberIds[0]],
      amount: '80000'
    });

    // G4: Y trả 60.000 chia đều Y, X rồi X rời nhóm → không còn hiện.
    const g4 = await group(1);
    const xInG4 = await join(g4.groupId, x);
    await seedExpense(expenses, {
      groupId: g4.groupId,
      payerUserId: g4.userIds[0],
      payerMemberId: g4.memberIds[0],
      participantMemberIds: [g4.memberIds[0], xInG4],
      amount: '60000'
    });
    await ds.query(`UPDATE group_members SET left_at = now() WHERE id = $1`, [xInG4]);

    const page1 = await balances.listMyPayables(x, 1, 1);
    const page2 = await balances.listMyPayables(x, 2, 1);

    expect(page1).toMatchObject({ page: 1, limit: 1, total: 2, totalAmount: '150000' });
    expect(page1.items).toEqual([
      {
        groupId: g1.groupId,
        groupName: 'Nhóm test',
        memberId: g1.memberIds[0],
        displayName: 'user0',
        avatarUrl: null,
        amount: '100000'
      }
    ]);
    expect(page2.items).toEqual([
      {
        groupId: g2.groupId,
        groupName: 'Nhóm test',
        memberId: g2.memberIds[0],
        displayName: 'user0',
        avatarUrl: null,
        amount: '50000'
      }
    ]);
  });
});
