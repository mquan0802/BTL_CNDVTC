import { Repository } from 'typeorm';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import { BalancesService } from './balances.service';

const GROUPS = [
  { myMemberId: 'me-a', groupId: 'g-a', groupName: 'Đà Lạt' },
  { myMemberId: 'me-b', groupId: 'g-b', groupName: 'Phòng trọ' },
  { myMemberId: 'me-c', groupId: 'g-c', groupName: 'Cà phê' }
];

/** Số dư từng nhóm; thuật toán gợi ý thật chạy trên đây. */
const BALANCES: Record<string, Record<string, string>> = {
  'g-a': { 'me-a': '-200000', 'm-ha': '200000' },
  'g-b': { 'me-b': '-350000', 'm-lan': '200000', 'm-minh': '150000' },
  // Người khác nợ mình — không được hiện trong "Bạn cần trả".
  'g-c': { 'me-c': '999000', 'm-x': '-999000' }
};

const PROFILES = [
  { memberId: 'm-ha', displayName: 'Hà', avatarUrl: null },
  { memberId: 'm-lan', displayName: 'Lan', avatarUrl: 'https://a/lan.png' },
  { memberId: 'm-minh', displayName: 'Minh', avatarUrl: null }
];

/** `memberRepo.query` giả: câu lấy nhóm trả GROUPS, câu lấy tên trả các hồ sơ được hỏi. */
function makeService(groups = GROUPS, balances = BALANCES) {
  const query = jest.fn((sql: string, params: unknown[]): Promise<unknown[]> => {
    if (sql.includes('JOIN groups')) return Promise.resolve(groups);
    if (sql.includes('JOIN users')) {
      const ids = params[0] as string[];
      return Promise.resolve(PROFILES.filter((p) => ids.includes(p.memberId)));
    }
    return Promise.reject(new Error(`SQL không mong đợi: ${sql}`));
  });
  const service = new BalancesService({ query } as unknown as Repository<GroupMemberEntity>, {} as UsersService);
  jest
    .spyOn(service, 'getBalancesForGroups')
    .mockImplementation((ids: string[]) => Promise.resolve(new Map(ids.map((id) => [id, balances[id] ?? {}]))));
  return { service, query };
}

describe('BalancesService.listMyPayables', () => {
  it('gộp dòng mình là người trả ở mọi nhóm, nhiều tiền trước, bằng tiền thì theo groupId', async () => {
    const { service } = makeService();

    const page = await service.listMyPayables('u-me', 1, 20);

    expect(page).toEqual({
      items: [
        { groupId: 'g-a', groupName: 'Đà Lạt', memberId: 'm-ha', displayName: 'Hà', avatarUrl: null, amount: '200000' },
        {
          groupId: 'g-b',
          groupName: 'Phòng trọ',
          memberId: 'm-lan',
          displayName: 'Lan',
          avatarUrl: 'https://a/lan.png',
          amount: '200000'
        },
        {
          groupId: 'g-b',
          groupName: 'Phòng trọ',
          memberId: 'm-minh',
          displayName: 'Minh',
          avatarUrl: null,
          amount: '150000'
        }
      ],
      page: 1,
      limit: 20,
      total: 3,
      totalAmount: '550000'
    });
  });

  it('cắt trang; total và totalAmount tính trên mọi trang; chỉ tra tên người trong trang', async () => {
    const { service, query } = makeService();

    const page2 = await service.listMyPayables('u-me', 2, 2);

    expect(page2.items.map((i) => i.memberId)).toEqual(['m-minh']);
    expect(page2).toMatchObject({ page: 2, limit: 2, total: 3, totalAmount: '550000' });
    const profileCall = query.mock.calls.find(([sql]) => sql.includes('JOIN users'));
    expect(profileCall?.[1]).toEqual([['m-minh']]);
  });

  it('trang vượt quá số trang: items rỗng, không tra tên', async () => {
    const { service, query } = makeService();

    const page = await service.listMyPayables('u-me', 9, 20);

    expect(page).toMatchObject({ items: [], total: 3, totalAmount: '550000' });
    expect(query.mock.calls.some(([sql]) => sql.includes('JOIN users'))).toBe(false);
  });

  it('không ở nhóm nào: trang rỗng, totalAmount "0"', async () => {
    const { service } = makeService([]);

    await expect(service.listMyPayables('u-me', 1, 20)).resolves.toEqual({
      items: [],
      page: 1,
      limit: 20,
      total: 0,
      totalAmount: '0'
    });
  });

  it('bất biến: totalAmount bằng đúng số dư âm của mình', async () => {
    const { service } = makeService([GROUPS[1]]);

    const page = await service.listMyPayables('u-me', 1, 20);

    expect(page.totalAmount).toBe('350000');
  });
});

describe('BalancesService.computeFriendDebts', () => {
  it('cộng nợ theo gợi ý qua mọi nhóm; nhóm mình cân bằng thì người khác nợ nhau không tính cho mình', async () => {
    const members = [
      { id: 'me-a', groupId: 'g-a', userId: 'u-me' },
      { id: 'x-a', groupId: 'g-a', userId: 'u-x' },
      { id: 'me-b', groupId: 'g-b', userId: 'u-me' },
      { id: 'x-b', groupId: 'g-b', userId: 'u-x' },
      { id: 'y-b', groupId: 'g-b', userId: 'u-y' }
    ];
    const find = jest.fn().mockResolvedValue(members);
    const service = new BalancesService({ find } as unknown as Repository<GroupMemberEntity>, {} as UsersService);
    jest.spyOn(service, 'getBalancesForGroups').mockResolvedValue(
      new Map([
        ['g-a', { 'me-a': '300', 'x-a': '-300' }],
        // Mình cân bằng; Y nợ X — không phải việc của mình.
        ['g-b', { 'me-b': '0', 'x-b': '500', 'y-b': '-500' }]
      ])
    );

    const totals = await service.computeFriendDebts('u-me', [
      { groupId: 'g-a', groupName: 'A', myMemberId: 'me-a' },
      { groupId: 'g-b', groupName: 'B', myMemberId: 'me-b' }
    ]);

    expect(totals.map((t) => [t.friendId, t.netAmount, t.groups.map((g) => g.id)])).toEqual([
      ['u-x', '300', ['g-a', 'g-b']],
      ['u-y', '0', ['g-b']]
    ]);
  });

  it('không ở nhóm nào: rỗng, không truy vấn', async () => {
    const find = jest.fn();
    const service = new BalancesService({ find } as unknown as Repository<GroupMemberEntity>, {} as UsersService);

    await expect(service.computeFriendDebts('u-me', [])).resolves.toEqual([]);
    expect(find).not.toHaveBeenCalled();
  });
});
