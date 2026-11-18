import { formatMoney, parseMoney, SettlementSuggestion } from 'src/common/money';

/** Một nhóm mình đang ở: id, tên, và id thành viên của chính mình trong nhóm đó. */
export interface FriendDebtGroupRow {
  groupId: string;
  groupName: string;
  myMemberId: string;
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

  const byFriend = new Map<string, { net: bigint; groups: SharedGroupRef[] }>();
  const entry = (friendId: string) => {
    let e = byFriend.get(friendId);
    if (!e) byFriend.set(friendId, (e = { net: 0n, groups: [] }));
    return e;
  };

  for (const g of groups) {
    const ref: SharedGroupRef = { id: g.groupId, name: g.groupName, memberCount: memberCount.get(g.groupId) ?? 0 };
    for (const m of members) {
      if (m.groupId === g.groupId && m.userId !== myUserId) entry(m.userId).groups.push(ref);
    }
    for (const s of suggestionsByGroup.get(g.groupId) ?? []) {
      const amount = parseMoney(s.amount);
      if (s.toMemberId === g.myMemberId) {
        const friendId = userOfMember.get(s.fromMemberId);
        if (friendId) entry(friendId).net += amount;
      } else if (s.fromMemberId === g.myMemberId) {
        const friendId = userOfMember.get(s.toMemberId);
        if (friendId) entry(friendId).net -= amount;
      }
    }
  }

  const abs = (v: bigint) => (v < 0n ? -v : v);
  return [...byFriend.entries()]
    .sort(([idA, a], [idB, b]) => {
      const diff = abs(b.net) - abs(a.net);
      if (diff !== 0n) return diff > 0n ? 1 : -1;
      return idA < idB ? -1 : idA > idB ? 1 : 0;
    })
    .map(([friendId, e]) => ({
      friendId,
      netAmount: formatMoney(e.net),
      groups: [...e.groups].sort((a, b) => a.memberCount - b.memberCount || a.name.localeCompare(b.name))
    }));
}
