import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { QueryFailedError } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { SettlementEntity } from './entities/settlement.entity';
import { SettlementsService } from './settlements.service';

jest.mock('typeorm-transactional', () => ({ Transactional: () => jest.fn() }));

export const GROUP_ID = 'group-1';
// A là chủ nợ (được nhóm nợ), B là người nợ, C là thành viên không liên quan.
export const A = { userId: 'user-a', memberId: 'member-a' };
export const B = { userId: 'user-b', memberId: 'member-b' };
export const C = { userId: 'user-c', memberId: 'member-c' };

export const memberOf = (m: { userId: string; memberId: string }): GroupMemberEntity =>
  ({ id: m.memberId, userId: m.userId, groupId: GROUP_ID, role: 'MEMBER', leftAt: null }) as GroupMemberEntity;

export function makeSettlement(over: Partial<SettlementEntity> = {}): SettlementEntity {
  return Object.assign(new SettlementEntity(), {
    id: 'settlement-1',
    groupId: GROUP_ID,
    payerMemberId: B.memberId,
    payeeMemberId: A.memberId,
    amount: '30000',
    paymentMethod: 'MANUAL',
    status: 'AWAITING_CONFIRMATION',
    createdByMemberId: B.memberId,
    confirmedAt: null,
    createdAt: new Date('2026-10-02T00:00:00Z'),
    ...over
  });
}

export async function buildService() {
  const repo = {
    create: jest.fn((v: Partial<SettlementEntity>) => Object.assign(new SettlementEntity(), { id: 'new-1', ...v })),
    save: jest.fn((e: SettlementEntity) => Promise.resolve(e)),
    findOne: jest.fn(),
    find: jest.fn()
  };
  const groups = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    getMembership: jest.fn(),
    getActiveMembers: jest.fn().mockResolvedValue([memberOf(A), memberOf(B), memberOf(C)])
  };
  const balances = { getBalances: jest.fn() };
  const expenses = { lockAllActiveExpenses: jest.fn().mockResolvedValue(2) };
  const ledger = { appendAfterCommit: jest.fn() };

  const moduleRef = await Test.createTestingModule({
    providers: [
      SettlementsService,
      { provide: getRepositoryToken(SettlementEntity), useValue: repo },
      { provide: GroupsService, useValue: groups },
      { provide: BalancesService, useValue: balances },
      { provide: ExpensesService, useValue: expenses },
      { provide: LedgerService, useValue: ledger }
    ]
  }).compile();

  return { service: moduleRef.get(SettlementsService), repo, groups, balances, expenses, ledger };
}

describe('SettlementsService — tạo thanh toán / yêu cầu', () => {
  // B nợ nhóm 50.000, A được nhóm nợ 100.000.
  const balancesOf = { [A.memberId]: '100000', [B.memberId]: '-50000', [C.memberId]: '-50000' };

  describe('createManual', () => {
    it('tạo dòng AWAITING_CONFIRMATION với người trả là chính mình và ghi SETTLEMENT_CREATED', async () => {
      const { service, balances, ledger } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);

      const result = await service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '30000' });

      expect(result).toMatchObject({
        groupId: GROUP_ID,
        payerMemberId: B.memberId,
        payeeMemberId: A.memberId,
        createdByMemberId: B.memberId,
        amount: '30000',
        paymentMethod: 'MANUAL',
        status: 'AWAITING_CONFIRMATION'
      });
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          groupId: GROUP_ID,
          actorUserId: B.userId,
          action: LedgerEntryType.SETTLEMENT_CREATED,
          targetType: 'settlement'
        })
      );
    });

    it('từ chối trả quá nợ (vượt min hai số dư)', async () => {
      const { service, balances } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);

      await expect(
        service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '50001' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT' });
    });

    it('từ chối khi số tiền bằng 0', async () => {
      const { service, balances } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);

      await expect(service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '0' })).rejects.toMatchObject({
        errorCode: 'INVALID_SETTLEMENT_AMOUNT'
      });
    });

    it('từ chối khi đối phương là chính mình hoặc không phải thành viên đang hoạt động', async () => {
      const { service, balances } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);

      await expect(service.createManual(memberOf(B), { toMemberId: B.memberId, amount: '1000' })).rejects.toMatchObject(
        {
          errorCode: 'INVALID_COUNTERPARTY'
        }
      );
      await expect(
        service.createManual(memberOf(B), { toMemberId: 'not-a-member', amount: '1000' })
      ).rejects.toMatchObject({ errorCode: 'INVALID_COUNTERPARTY' });
    });
  });

  describe('createRequest', () => {
    it('tạo dòng PENDING: người yêu cầu là người nhận, đối phương là người trả, phương thức MANUAL', async () => {
      const { service, balances, repo, ledger } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(null);

      const result = await service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '50000' });

      expect(result).toMatchObject({
        payerMemberId: B.memberId,
        payeeMemberId: A.memberId,
        createdByMemberId: A.memberId,
        paymentMethod: 'MANUAL',
        status: 'PENDING'
      });
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.SETTLEMENT_REQUESTED, actorUserId: A.userId })
      );
    });

    it('từ chối khi cả hai số dư bằng 0', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue({ [A.memberId]: '0', [B.memberId]: '0' });
      repo.findOne.mockResolvedValue(null);

      await expect(
        service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '50000' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT' });
    });

    it('từ chối khi vượt min(nợ của B, phần nhóm nợ A) — A chỉ được nhóm nợ 30.000', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue({ [A.memberId]: '30000', [B.memberId]: '-50000' });
      repo.findOne.mockResolvedValue(null);

      await expect(
        service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '40000' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT' });
      await expect(
        service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '30000' })
      ).resolves.toMatchObject({ amount: '30000', status: 'PENDING' });
    });

    it('QT-18: từ chối khi cặp này đã có yêu cầu PENDING (kiểm cả hai chiều)', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING' }));

      await expect(
        service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '10000' })
      ).rejects.toMatchObject({ errorCode: 'PENDING_REQUEST_EXISTS' });

      const where = (repo.findOne.mock.calls[0] as [{ where: unknown[] }])[0].where;
      expect(where).toEqual([
        { groupId: GROUP_ID, status: 'PENDING', payerMemberId: B.memberId, payeeMemberId: A.memberId },
        { groupId: GROUP_ID, status: 'PENDING', payerMemberId: A.memberId, payeeMemberId: B.memberId }
      ]);
    });

    it('QT-18: lỗi 23505 từ index duy nhất (hai request chạy đua) cũng thành PENDING_REQUEST_EXISTS', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(null);
      repo.save.mockRejectedValue(
        new QueryFailedError('INSERT', [], Object.assign(new Error('duplicate key'), { code: '23505' }))
      );

      await expect(
        service.createRequest(memberOf(A), { toMemberId: B.memberId, amount: '10000' })
      ).rejects.toMatchObject({ errorCode: 'PENDING_REQUEST_EXISTS' });
    });
  });
});
