import { aggregateFriendDebts, FriendDebtGroupRow, MemberRow } from './friend-debts';

describe('aggregateFriendDebts', () => {
  const ME = 'u-me';
  const pair: FriendDebtGroupRow = {
    groupId: 'g-pair',
    groupName: 'Tôi, X',
    myMemberId: 'm-me-1',
    groupKind: 'HIDDEN'
  };
  const trio: FriendDebtGroupRow = { groupId: 'g-trio', groupName: 'Tôi, X, Y', myMemberId: 'm-me-2' };
  const members: MemberRow[] = [
    { id: 'm-me-1', groupId: 'g-pair', userId: ME },
    { id: 'm-x-1', groupId: 'g-pair', userId: 'u-x' },
    { id: 'm-me-2', groupId: 'g-trio', userId: ME },
    { id: 'm-x-2', groupId: 'g-trio', userId: 'u-x' },
    { id: 'm-y-2', groupId: 'g-trio', userId: 'u-y' }
  ];

  it('cộng dòng "bạn trả tôi", trừ dòng "tôi trả bạn", gộp qua mọi nhóm ẩn', () => {
    const result = aggregateFriendDebts(
      ME,
      [pair, trio],
      members,
      new Map([
        ['g-pair', [{ fromMemberId: 'm-x-1', toMemberId: 'm-me-1', amount: '200' }]],
        [
          'g-trio',
          [
            { fromMemberId: 'm-me-2', toMemberId: 'm-x-2', amount: '50' },
            { fromMemberId: 'm-y-2', toMemberId: 'm-me-2', amount: '30' }
          ]
        ]
      ])
    );

    expect(result).toEqual([
      {
        friendId: 'u-x',
        netAmount: '150',
        groups: [
          { id: 'g-pair', name: 'Tôi, X', memberCount: 2, kind: 'HIDDEN', amount: '200' },
          { id: 'g-trio', name: 'Tôi, X, Y', memberCount: 3, kind: 'GROUP', amount: '-50' }
        ]
      },
      {
        friendId: 'u-y',
        netAmount: '30',
        groups: [{ id: 'g-trio', name: 'Tôi, X, Y', memberCount: 3, kind: 'GROUP', amount: '30' }]
      }
    ]);
  });

  it('dòng gợi ý giữa hai người khác không tính cho tôi; bạn đã cân bằng vẫn có dòng, xếp sau', () => {
    const result = aggregateFriendDebts(
      ME,
      [trio],
      members,
      new Map([['g-trio', [{ fromMemberId: 'm-y-2', toMemberId: 'm-x-2', amount: '999' }]]])
    );

    expect(result.map((r) => [r.friendId, r.netAmount])).toEqual([
      ['u-x', '0'],
      ['u-y', '0']
    ]);
  });

  it('số nợ lớn hơn (theo trị tuyệt đối) xếp trước, kể cả số âm', () => {
    const result = aggregateFriendDebts(
      ME,
      [trio],
      members,
      new Map([
        [
          'g-trio',
          [
            { fromMemberId: 'm-me-2', toMemberId: 'm-x-2', amount: '500' },
            { fromMemberId: 'm-y-2', toMemberId: 'm-me-2', amount: '100' }
          ]
        ]
      ])
    );

    expect(result.map((r) => [r.friendId, r.netAmount])).toEqual([
      ['u-x', '-500'],
      ['u-y', '100']
    ]);
  });
});
