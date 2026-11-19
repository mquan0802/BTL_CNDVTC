import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { FriendDebtService } from 'src/modules/friendships/friend-debt.service';
import { FriendshipsService } from 'src/modules/friendships/friendships.service';
import { FRIEND_NOTIFICATION_DISPATCHER } from 'src/modules/friendships/interfaces/friend-notification-dispatcher.interface';
import { createIntegrationModule, purgeSeeded, seedExpense, seedGroup } from 'src/test-support/integration-module';
import { HiddenGroupsService } from './hidden-groups.service';

describe('HiddenGroupsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: HiddenGroupsService;
  let expenses: ExpensesService;
  let friendDebt: FriendDebtService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [
        HiddenGroupsService,
        FriendDebtService,
        FriendshipsService,
        { provide: FRIEND_NOTIFICATION_DISPATCHER, useValue: {} }
      ]
    });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(HiddenGroupsService);
    expenses = moduleRef.get(ExpensesService);
    friendDebt = moduleRef.get(FriendDebtService);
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

  // Spec 2026-11-19-ban-be-so-no-design.md, Mục 5: trả ở tab Bạn bè (màn "Nợ với X") thì Sổ nợ cập nhật.
  it('trả nguồn Sổ nợ: chi tiết nợ bạn bè mất nguồn đó, Chi riêng về 0, thanh toán vào lịch sử', async () => {
    const [me, x] = await users(2);
    await befriend(me, x);
    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meMember, xMember] = [await memberId(groupId, me), await memberId(groupId, x)];
    await seedExpense(expenses, {
      groupId,
      payerUserId: me,
      payerMemberId: meMember,
      participantMemberIds: [xMember],
      amount: '200'
    });

    const before = await friendDebt.detail(x, me);
    expect(before.netAmount).toBe('-200');
    expect(before.sources).toEqual([
      {
        groupId,
        kind: 'HIDDEN',
        name: expect.any(String) as string,
        otherMemberNames: [],
        myMemberId: xMember,
        friendMemberId: meMember,
        amount: '-200',
        openSettlement: null
      }
    ]);

    // X báo đã chuyển: phía tôi (người nhận) thấy thanh toán chờ xác nhận ở đúng nguồn.
    const [{ id: settlementId }] = await ds.query<{ id: string }[]>(
      `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
       VALUES ($1, $2, $3, '200', 'MANUAL', 'AWAITING_CONFIRMATION', $2) RETURNING id`,
      [groupId, xMember, meMember]
    );
    const awaiting = await friendDebt.detail(me, x);
    expect(awaiting.sources[0].openSettlement).toEqual({
      id: settlementId,
      status: 'AWAITING_CONFIRMATION',
      amount: '200',
      payerIsMe: false
    });

    await ds.query(
      `UPDATE settlements SET status = 'COMPLETED', confirmed_at = now() + interval '1 minute' WHERE id = $1`,
      [settlementId]
    );
    expect(await friendDebt.detail(x, me)).toEqual(expect.objectContaining({ netAmount: '0', sources: [] }));
    expect(await service.listDebts(me)).toEqual([expect.objectContaining({ friendId: x, netAmount: '0' })]);

    // Tab Chi riêng chỉ có khoản chi; thanh toán nằm ở Lịch sử thanh toán của tab Bạn bè.
    const mine = await service.listExpenses(me, 20);
    expect(mine.items.map((i) => [i.amount, i.paidByMe, i.myShare])).toEqual([['200', true, '0']]);
    expect(mine.items[0].otherMemberNames).toHaveLength(1);
    const theirs = await service.listExpenses(x, 20);
    expect(theirs.items[0]).toEqual(expect.objectContaining({ paidByMe: false, myShare: '200' }));
    const history = await friendDebt.listPayments(me, 20);
    expect(history.items).toEqual([expect.objectContaining({ id: settlementId, paidByMe: false, kind: 'HIDDEN' })]);
  });

  it('listExpenses: bỏ khoản của nhóm thường; phân trang con trỏ không trùng, không sót', async () => {
    const seededGroup = await seedGroup(ds, 2);
    seeded.groupIds.push(seededGroup.groupId);
    seeded.userIds.push(...seededGroup.userIds);
    const [me, x] = seededGroup.userIds;
    await befriend(me, x);
    const [gMe, gX] = [await memberId(seededGroup.groupId, me), await memberId(seededGroup.groupId, x)];
    await seedExpense(expenses, {
      groupId: seededGroup.groupId,
      payerUserId: me,
      payerMemberId: gMe,
      participantMemberIds: [gX],
      amount: '99'
    });

    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meMember, xMember] = [await memberId(groupId, me), await memberId(groupId, x)];
    const ids: string[] = [];
    for (let i = 0; i < 5; i++) {
      const e = await seedExpense(expenses, {
        groupId,
        payerUserId: me,
        payerMemberId: meMember,
        participantMemberIds: [xMember],
        amount: '10'
      });
      ids.push(e.id);
    }

    const seen: string[] = [];
    let cursor: string | undefined;
    const sizes: number[] = [];
    do {
      const page = await service.listExpenses(me, 2, cursor);
      sizes.push(page.items.length);
      seen.push(...page.items.map((i) => i.id));
      cursor = page.nextCursor ?? undefined;
    } while (cursor);

    expect(sizes).toEqual([2, 2, 1]);
    expect([...seen].sort()).toEqual([...ids].sort());
    await expect(service.listExpenses(me, 2, 'rac')).rejects.toBeInstanceOf(BadRequestException);
  });

  it('listExpenses lọc theo ai trả và khoảng ngày chi; ghép hai bộ lọc vẫn phân trang đủ', async () => {
    const [me, x] = await users(2);
    await befriend(me, x);
    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meM, xM] = [await memberId(groupId, me), await memberId(groupId, x)];
    // [người trả, ngày chi]
    const plan: [string, string, string][] = [
      [me, meM, '2026-10-15T12:00:00+07:00'],
      [me, meM, '2026-11-02T12:00:00+07:00'],
      [me, meM, '2026-11-10T12:00:00+07:00'],
      [x, xM, '2026-11-05T12:00:00+07:00'],
      [x, xM, '2026-10-20T12:00:00+07:00']
    ];
    const idOf: string[] = [];
    for (const [payerUserId, payerMemberId, spentAt] of plan) {
      const e = await seedExpense(expenses, {
        groupId,
        payerUserId,
        payerMemberId,
        participantMemberIds: [meM, xM],
        amount: '10'
      });
      await ds.query(`UPDATE expenses SET spent_at = $2 WHERE id = $1`, [e.id, spentAt]);
      idOf.push(e.id);
    }
    const all = async (filter: { paidBy?: 'me' | 'others'; from?: string; to?: string }) => {
      const ids: string[] = [];
      let cursor: string | undefined;
      do {
        const page = await service.listExpenses(me, 1, cursor, filter);
        ids.push(...page.items.map((i) => i.id));
        cursor = page.nextCursor ?? undefined;
      } while (cursor);
      return ids;
    };
    const november = { from: '2026-11-01T00:00:00+07:00', to: '2026-12-01T00:00:00+07:00' };

    expect(await all({ paidBy: 'me' })).toEqual([idOf[2], idOf[1], idOf[0]]);
    expect(await all({ paidBy: 'others' })).toEqual([idOf[3], idOf[4]]);
    expect(await all(november)).toEqual([idOf[2], idOf[3], idOf[1]]);
    expect(await all({ paidBy: 'me', ...november })).toEqual([idOf[2], idOf[1]]);
    // `to` không tính chính mốc đó.
    expect(await all({ from: '2026-11-02T12:00:00+07:00', to: '2026-11-10T12:00:00+07:00' })).toEqual([
      idOf[3],
      idOf[1]
    ]);
  });

  it('listExpenses tìm theo tên khoản không dấu; % là chữ thường, không phải ký tự đại diện', async () => {
    const [me, x] = await users(2);
    await befriend(me, x);
    const { groupId } = await service.openHiddenGroup(me, [x]);
    const [meM, xM] = [await memberId(groupId, me), await memberId(groupId, x)];
    const titles = ['Ăn trưa văn phòng', 'Cà phê', 'Giảm 50% vé xem phim', 'Giảm 500 nghìn'];
    const idOf = new Map<string, string>();
    for (const title of titles) {
      const e = await seedExpense(expenses, {
        groupId,
        payerUserId: me,
        payerMemberId: meM,
        participantMemberIds: [xM],
        amount: '10'
      });
      await ds.query(`UPDATE expenses SET title = $2 WHERE id = $1`, [e.id, title]);
      idOf.set(title, e.id);
    }
    const found = async (q: string) => (await service.listExpenses(me, 20, undefined, { q })).items.map((i) => i.title);

    expect(await found('AN TRUA')).toEqual(['Ăn trưa văn phòng']);
    expect(await found('ca phe')).toEqual(['Cà phê']);
    expect(await found('50%')).toEqual(['Giảm 50% vé xem phim']);
    expect((await found('   ')).sort()).toEqual([...titles].sort());
  });

  it('debt-summary đếm thanh toán chờ mình xác nhận; lịch sử thanh toán chỉ có COMPLETED của mình, phân trang đủ', async () => {
    const [me, x, y] = await users(3);
    await befriend(me, x);
    await befriend(me, y);
    const { groupId } = await service.openHiddenGroup(me, [x, y]);
    const [meM, xM, yM] = [await memberId(groupId, me), await memberId(groupId, x), await memberId(groupId, y)];
    await seedExpense(expenses, {
      groupId,
      payerUserId: me,
      payerMemberId: meM,
      participantMemberIds: [xM, yM],
      amount: '300'
    });
    const insert = (payer: string, payee: string, status: string, minutes: number) =>
      ds.query(
        `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id, confirmed_at)
         VALUES ($1, $2, $3, '10', 'MANUAL', $4::varchar, $2, CASE WHEN $4::varchar = 'COMPLETED' THEN now() + make_interval(mins => $5::int) END)`,
        [groupId, payer, payee, status, minutes]
      );
    await insert(xM, meM, 'AWAITING_CONFIRMATION', 0);
    await insert(xM, meM, 'COMPLETED', 1);
    await insert(yM, meM, 'COMPLETED', 2);
    await insert(meM, yM, 'COMPLETED', 3);
    await insert(xM, yM, 'COMPLETED', 4); // không dính tới mình

    const summary = await friendDebt.list(me, 20);
    expect(summary.items.find((i) => i.friendId === x)?.awaitingMyConfirmation).toBe(1);
    expect(summary.items.find((i) => i.friendId === y)?.awaitingMyConfirmation).toBe(0);

    const seen: { paidByMe: boolean; counterpartUserId: string; kind: string }[] = [];
    let cursor: string | undefined;
    do {
      const page = await friendDebt.listPayments(me, 2, cursor);
      seen.push(...page.items);
      cursor = page.nextCursor ?? undefined;
    } while (cursor);
    expect(seen.map((p) => [p.paidByMe, p.counterpartUserId, p.kind])).toEqual([
      [true, y, 'HIDDEN'],
      [false, y, 'HIDDEN'],
      [false, x, 'HIDDEN']
    ]);
  });

  it('chi tiết nợ với người không phải bạn bè: 403', async () => {
    const [me, stranger] = await users(2);
    await expect(friendDebt.detail(me, stranger)).rejects.toBeInstanceOf(ForbiddenException);
  });
});
