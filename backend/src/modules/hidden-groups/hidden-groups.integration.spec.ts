import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from 'src/modules/friendships/interfaces/friend-notification-dispatcher.interface';
import { createIntegrationModule, purgeSeeded, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { HiddenGroupsService } from './hidden-groups.service';

describe('HiddenGroupsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: HiddenGroupsService;
  let expenses: ExpensesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [HiddenGroupsService, FriendshipsService, { provide: FRIEND_NOTIFICATION_DISPATCHER, useValue: {} }]
    });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(HiddenGroupsService);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  // DB test dùng chung: dọn cả nhóm ẩn do service tạo, group_settings và friendships (purgeSeeded không biết hai bảng này).
  afterEach(async () => {
    const created = await ds.query<{ id: string }[]>(
      `SELECT DISTINCT group_id AS id FROM group_members WHERE user_id = ANY($1::uuid[])`,
      [seeded.userIds]
    );
    for (const { id } of created) if (!seeded.groupIds.includes(id)) seeded.groupIds.push(id);
    await ds.query(`DELETE FROM settlements WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    await ds.query(`DELETE FROM group_settings WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    await ds.query(`DELETE FROM friendships WHERE user_low_id = ANY($1::uuid[]) OR user_high_id = ANY($1::uuid[])`, [
      seeded.userIds
    ]);
    await purgeSeeded(ds, seeded);
    seeded.groupIds.length = 0;
    seeded.userIds.length = 0;
  });

  async function users(count: number): Promise<string[]> {
    const result = await seedGroup(ds, count);
    seeded.groupIds.push(result.groupId);
    seeded.userIds.push(...result.userIds);
    return result.userIds;
  }

  async function befriend(a: string, b: string): Promise<void> {
    const [low, high] = a < b ? [a, b] : [b, a];
    await ds.query(`INSERT INTO friendships (user_low_id, user_high_id, friend_date) VALUES ($1, $2, now())`, [
      low,
      high
    ]);
  }

  async function memberId(groupId: string, userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `SELECT id FROM group_members WHERE group_id = $1 AND user_id = $2`,
      [groupId, userId]
    );
    return row.id;
  }

  it('cùng tập người, khác thứ tự, gọi song song: đúng một nhóm HIDDEN, mọi người là MEMBER', async () => {
    const [me, x, y] = await users(3);
    await befriend(me, x);
    await befriend(me, y);

    const [a, b] = await Promise.all([service.openHiddenGroup(me, [x, y]), service.openHiddenGroup(me, [y, x])]);

    expect(a.groupId).toBe(b.groupId);
    const [group] = await ds.query<{ kind: string; member_key: string }[]>(
      `SELECT kind, member_key FROM groups WHERE id = $1`,
      [a.groupId]
    );
    expect(group).toEqual({ kind: 'HIDDEN', member_key: [me, x, y].sort().join(',') });
    const roles = await ds.query<{ role: string }[]>(`SELECT role FROM group_members WHERE group_id = $1`, [a.groupId]);
    expect(roles.map((r) => r.role)).toEqual(['MEMBER', 'MEMBER', 'MEMBER']);
    const [settings] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM group_settings WHERE group_id = $1`, [
      a.groupId
    ]);
    expect(settings.n).toBe('1');
  });

  it('từ chối người không phải bạn, và từ chối khi danh sách có chính mình', async () => {
    const [me, x, stranger] = await users(3);
    await befriend(me, x);

    await expect(service.openHiddenGroup(me, [x, stranger])).rejects.toBeInstanceOf(ForbiddenException);
    await expect(service.openHiddenGroup(me, [me, x])).rejects.toBeInstanceOf(BadRequestException);
    const [count] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM groups WHERE member_key = $1`, [
      [me, x, stranger].sort().join(',')
    ]);
    expect(count.n).toBe('0');
  });

  it('listDebts: X nợ tôi 100 thì hai phía thấy ±100; X trả xong thì về 0 mà vẫn còn dòng', async () => {
    const [me, x] = await users(2);
    await befriend(me, x);
    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meMember, xMember] = [await memberId(groupId, me), await memberId(groupId, x)];
    await seedExpense(expenses, {
      groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [xMember],
      amount: '100'
    });

    expect(await service.listDebts(me)).toEqual([
      expect.objectContaining({ friendId: x, netAmount: '100', groups: [expect.objectContaining({ id: groupId })] })
    ]);
    expect(await service.listDebts(x)).toEqual([expect.objectContaining({ friendId: me, netAmount: '-100' })]);

    await ds.query(
      `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
       VALUES ($1, $2, $3, '100', 'MANUAL', 'COMPLETED', $2)`,
      [groupId, xMember, meMember]
    );
    expect(await service.listDebts(me)).toEqual([expect.objectContaining({ friendId: x, netAmount: '0' })]);
  });
});
