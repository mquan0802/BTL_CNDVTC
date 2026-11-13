import { Repository } from 'typeorm';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { UsersService } from 'src/modules/users/users.service';
import { BalancesService } from './balances.service';

const GROUPS = [
  { myMemberId: 'me-a', groupId: 'g-a', groupName: 'Đà Lạt' },
  { myMemberId: 'me-b', groupId: 'g-b', groupName: 'Phòng trọ' }
];

const SUGGESTIONS: Record<string, { fromMemberId: string; toMemberId: string; amount: string }[]> = {
  'g-a': [
    { fromMemberId: 'me-a', toMemberId: 'm-ha', amount: '200000' },
    // Người khác nợ mình — không được hiện.
    { fromMemberId: 'm-x', toMemberId: 'me-a', amount: '999000' }
  ],
  'g-b': [
    { fromMemberId: 'me-b', toMemberId: 'm-minh', amount: '150000' },
    { fromMemberId: 'me-b', toMemberId: 'm-lan', amount: '200000' }
  ]
};

const PROFILES = [
  { memberId: 'm-ha', displayName: 'Hà', avatarUrl: null },
  { memberId: 'm-lan', displayName: 'Lan', avatarUrl: 'https://a/lan.png' },
  { memberId: 'm-minh', displayName: 'Minh', avatarUrl: null }
];

/** `memberRepo.query` giả: câu lấy nhóm trả GROUPS, câu lấy tên trả các hồ sơ được hỏi. */
function makeService(groups = GROUPS) {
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
    .spyOn(service, 'getSettlementSuggestions')
    .mockImplementation((groupId: string) => Promise.resolve({ suggestions: SUGGESTIONS[groupId] ?? [] }));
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

  it('bất biến: totalAmount bằng đúng số dư âm của mình (thuật toán gợi ý thật)', async () => {
    const { service } = makeService([{ myMemberId: 'me-a', groupId: 'g-a', groupName: 'Đà Lạt' }]);
    (service.getSettlementSuggestions as jest.Mock).mockRestore();
    jest.spyOn(service, 'getBalances').mockResolvedValue({ 'me-a': '-300000', 'm-ha': '200000', 'm-lan': '100000' });

    const page = await service.listMyPayables('u-me', 1, 20);

    expect(page.totalAmount).toBe('300000');
    expect(page.items.map((i) => [i.memberId, i.amount])).toEqual([
      ['m-ha', '200000'],
      ['m-lan', '100000']
    ]);
  });
});
