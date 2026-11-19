import { formatMoney, parseMoney, SettlementSuggestion } from 'src/common/money';

/** Một nhóm mình đang ở: id, tên, và id thành viên của chính mình trong nhóm đó. */
export interface FriendDebtGroupRow {
  groupId: string;
  groupName: string;
  myMemberId: string;
  /** Không có thì coi là nhóm thường. */
  groupKind?: 'GROUP' | 'HIDDEN';
}

export interface MemberRow {
  id: string;
  groupId: string;
  userId: string;
}

export interface SharedGroupRef {
  id: string;
  name: string;
  memberCount: number;
  kind: 'GROUP' | 'HIDDEN';
  /** Nợ ròng với người bạn này trong riêng nhóm này, cùng quy ước dấu với netAmount. */
  amount: string;
}

export interface FriendDebtTotal {
  friendId: string;
  /** Dương: người đó nợ mình; âm: mình nợ người đó; "0": cân bằng. */
  netAmount: string;
  groups: SharedGroupRef[];
}

/**
 * Nghiệp vụ nợ theo người (đã chốt 2026-11-19, hướng a): số nợ ròng với từng người cùng nhóm, tính từ GỢI Ý THANH
 * TOÁN của từng nhóm (không phải cộng từng khoản chi giữa hai người) — để khớp màn kế hoạch thanh toán và về 0 khi
 * đã trả xong theo gợi ý. Dùng chung cho tab "Sổ nợ" (nhóm ẩn) và tổng nợ ở màn bạn bè (mọi nhóm chung).
 *
 *   net(tôi, X) = Σ_g [ Σ x của dòng gợi ý "X trả tôi" − Σ x của dòng gợi ý "tôi trả X" ]
 *
 * Mỗi người cùng nhóm đều có dòng, kể cả khi cân bằng; khác 0 xếp trước, số lớn (trị tuyệt đối) trước.
 */
export function aggregateFriendDebts(
  myUserId: string,
  groups: FriendDebtGroupRow[],
  members: MemberRow[],
  suggestionsByGroup: Map<string, SettlementSuggestion[]>
): FriendDebtTotal[] {
  const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
  const memberCount = new Map<string, number>();
  for (const m of members) memberCount.set(m.groupId, (memberCount.get(m.groupId) ?? 0) + 1);

  // Mỗi người bạn: nợ ròng theo từng nhóm chung (groupId → số có dấu).
  const byFriend = new Map<string, Map<string, bigint>>();
  const entry = (friendId: string) => {
    let e = byFriend.get(friendId);
    if (!e) byFriend.set(friendId, (e = new Map<string, bigint>()));
    return e;
  };
  const add = (friendId: string | undefined, groupId: string, amount: bigint) => {
    if (!friendId) return;
    const e = entry(friendId);
    e.set(groupId, (e.get(groupId) ?? 0n) + amount);
  };

  for (const g of groups) {
    for (const m of members) {
      if (m.groupId === g.groupId && m.userId !== myUserId) add(m.userId, g.groupId, 0n);
    }
    for (const s of suggestionsByGroup.get(g.groupId) ?? []) {
      const amount = parseMoney(s.amount);
      if (s.toMemberId === g.myMemberId) add(userOfMember.get(s.fromMemberId), g.groupId, amount);
      else if (s.fromMemberId === g.myMemberId) add(userOfMember.get(s.toMemberId), g.groupId, -amount);
    }
  }
  const groupOf = new Map(groups.map((g) => [g.groupId, g]));
  const totals = [...byFriend.entries()].map(([friendId, perGroup]) => ({
    friendId,
    net: [...perGroup.values()].reduce((a, b) => a + b, 0n),
    groups: [...perGroup.entries()].map(([id, amount]): SharedGroupRef => {
      const g = groupOf.get(id);
      return {
        id,
        name: g.groupName,
        memberCount: memberCount.get(id) ?? 0,
        kind: g.groupKind ?? 'GROUP',
        amount: formatMoney(amount)
      };
    })
  }));

  const abs = (v: bigint) => (v < 0n ? -v : v);
  return totals
    .sort((a, b) => {
      const diff = abs(b.net) - abs(a.net);
      if (diff !== 0n) return diff > 0n ? 1 : -1;
      return a.friendId < b.friendId ? -1 : a.friendId > b.friendId ? 1 : 0;
    })
    .map((e) => ({
      friendId: e.friendId,
      netAmount: formatMoney(e.net),
      groups: e.groups.sort((a, b) => a.memberCount - b.memberCount || a.name.localeCompare(b.name))
    }));
}
