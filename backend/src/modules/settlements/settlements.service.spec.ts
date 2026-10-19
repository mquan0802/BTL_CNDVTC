import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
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
    find: jest.fn(),
    update: jest.fn()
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

  /*
  [TẠM ĐÓNG TEST CHO createRequest]:
  Chức năng tạo yêu cầu thanh toán (đòi nợ riêng) tạm thời được đóng để tái thiết kế thành
  module riêng không ảnh hưởng số dư nhóm. Giữ nguyên test suite dưới đây để tái sử dụng
  khi chuyển sang module PersonalDebts mới.

  describe('createRequest', () => {
    it('tạo dòng PENDING: người yêu cầu là người nhận, đối phương là người trả, phương thức MANUAL', async () => {
      const { service, balances, repo, ledger } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(null);

      const result = await (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '50000' });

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
        (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '50000' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT' });
    });

    it('từ chối khi vượt min(nợ của B, phần nhóm nợ A) — A chỉ được nhóm nợ 30.000', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue({ [A.memberId]: '30000', [B.memberId]: '-50000' });
      repo.findOne.mockResolvedValue(null);

      await expect(
        (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '40000' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT' });
      await expect(
        (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '30000' })
      ).resolves.toMatchObject({ amount: '30000', status: 'PENDING' });
    });

    it('QT-18: từ chối khi cặp này đã có yêu cầu PENDING (kiểm cả hai chiều)', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING' }));

      await expect(
        (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '10000' })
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
        (service as any).createRequest(memberOf(A), { toMemberId: B.memberId, amount: '10000' })
      ).rejects.toMatchObject({ errorCode: 'PENDING_REQUEST_EXISTS' });
    });
  });
  */
});

describe('SettlementsService — chuyển trạng thái', () => {
  // Mỗi test dựng getMembership trả đúng thành viên theo userId.
  function withMemberships(groups: { getMembership: jest.Mock }) {
    const byUser: Record<string, GroupMemberEntity> = {
      [A.userId]: memberOf(A),
      [B.userId]: memberOf(B),
      [C.userId]: memberOf(C)
    };
    groups.getMembership.mockImplementation((_groupId: string, userId: string) =>
      Promise.resolve(byUser[userId] ?? null)
    );
  }

  it('dòng bị khóa ghi (pessimistic_write) khi chuyển trạng thái', async () => {
    const { service, repo, groups } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

    await service.markPaid('settlement-1', B.userId);

    expect(repo.findOne).toHaveBeenCalledWith(
      expect.objectContaining({ where: { id: 'settlement-1' }, lock: { mode: 'pessimistic_write' } })
    );
  });

  describe('markPaid', () => {
    it('người trả: PENDING → AWAITING_CONFIRMATION, ghi SETTLEMENT_MARKED_PAID', async () => {
      const { service, repo, groups, ledger } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

      const result = await service.markPaid('settlement-1', B.userId);

      expect(result.status).toBe('AWAITING_CONFIRMATION');
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.SETTLEMENT_MARKED_PAID, actorUserId: B.userId })
      );
    });

    it('người nhận bấm thì 403; người ngoài nhóm thì 404', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

      await expect(service.markPaid('settlement-1', A.userId)).rejects.toBeInstanceOf(ForbiddenException);
      await expect(service.markPaid('settlement-1', 'outsider')).rejects.toBeInstanceOf(NotFoundException);
    });

    it('sai trạng thái thì INVALID_TRANSITION (409)', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.markPaid('settlement-1', B.userId)).rejects.toMatchObject({
        errorCode: 'INVALID_TRANSITION'
      });
    });
  });

  describe('decline', () => {
    it('người trả từ chối yêu cầu PENDING → REJECTED', async () => {
      const { service, repo, groups, ledger } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

      const result = await service.decline('settlement-1', B.userId);

      expect(result.status).toBe('REJECTED');
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.SETTLEMENT_DECLINED })
      );
    });

    it('người nhận từ chối dòng AWAITING_CONFIRMATION → REJECTED; người trả thì 403', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.decline('settlement-1', B.userId)).rejects.toBeInstanceOf(ForbiddenException);
      await expect(service.decline('settlement-1', A.userId)).resolves.toMatchObject({ status: 'REJECTED' });
    });
  });

  describe('cancel', () => {
    it('chỉ người tạo hủy được; người khác 403', async () => {
      const { service, repo, groups, ledger } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

      await expect(service.cancel('settlement-1', B.userId)).rejects.toBeInstanceOf(ForbiddenException);
      await expect(service.cancel('settlement-1', A.userId)).resolves.toMatchObject({ status: 'CANCELLED' });
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.SETTLEMENT_CANCELLED })
      );
    });

    it('đã COMPLETED thì không hủy được', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'COMPLETED' }));

      await expect(service.cancel('settlement-1', B.userId)).rejects.toMatchObject({
        errorCode: 'INVALID_TRANSITION'
      });
    });
  });

  describe('confirm', () => {
    it('người nhận xác nhận → COMPLETED, khóa mọi khoản chi ACTIVE, ghi SETTLEMENT_CONFIRMED', async () => {
      const { service, repo, groups, expenses, ledger } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      const result = await service.confirm('settlement-1', A.userId);

      expect(result.status).toBe('COMPLETED');
      expect(result.confirmedAt).toBeInstanceOf(Date);
      expect(expenses.lockAllActiveExpenses).toHaveBeenCalledWith(GROUP_ID, A.userId);
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.SETTLEMENT_CONFIRMED, actorUserId: A.userId })
      );
    });

    it('người thứ ba (là thành viên nhóm) bấm confirm → 403, không khóa gì', async () => {
      const { service, repo, groups, expenses } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.confirm('settlement-1', C.userId)).rejects.toBeInstanceOf(ForbiddenException);
      expect(expenses.lockAllActiveExpenses).not.toHaveBeenCalled();
    });

    it('người trả tự confirm → 403', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.confirm('settlement-1', B.userId)).rejects.toBeInstanceOf(ForbiddenException);
    });
  });

  describe('completeSettlement', () => {
    it('nhận cả PENDING (webhook) và ghi đè amount bằng số thực nhận, số dự kiến vào before_data (QT-13)', async () => {
      const { service, repo, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', amount: '30000' }));

      const result = await service.completeSettlement('settlement-1', '28000', B.userId);

      expect(result).toMatchObject({ status: 'COMPLETED', amount: '28000' });
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_CONFIRMED,
          beforeData: expect.objectContaining({ status: 'PENDING', amount: '30000' }) as unknown,
          afterData: expect.objectContaining({ status: 'COMPLETED', amount: '28000' }) as unknown
        })
      );
    });

    it('từ chối khi đã ở trạng thái cuối', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'COMPLETED' }));

      await expect(service.completeSettlement('settlement-1', '30000', B.userId)).rejects.toMatchObject({
        errorCode: 'INVALID_TRANSITION'
      });
    });

    it('từ chối số tiền thực nhận bằng 0', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.completeSettlement('settlement-1', '0', B.userId)).rejects.toMatchObject({
        errorCode: 'INVALID_SETTLEMENT_AMOUNT'
      });
    });

    it('khóa khoản chi lỗi thì lỗi lan ra và không ghi nhật ký SETTLEMENT_CONFIRMED', async () => {
      const { service, repo, expenses, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));
      expenses.lockAllActiveExpenses.mockRejectedValue(new Error('boom'));

      await expect(service.completeSettlement('settlement-1', '30000', B.userId)).rejects.toThrow('boom');
      expect(ledger.appendAfterCommit).not.toHaveBeenCalled();
    });
  });

  describe('list / get', () => {
    it('list lọc theo nhóm và trạng thái', async () => {
      const { service, repo } = await buildService();
      repo.find.mockResolvedValue([]);

      await service.list(memberOf(A), 'PENDING');

      expect(repo.find).toHaveBeenCalledWith({
        where: { groupId: GROUP_ID, status: 'PENDING' },
        order: { createdAt: 'DESC' }
      });
    });

    it('get: người ngoài nhóm nhận 404', async () => {
      const { service, repo, groups } = await buildService();
      withMemberships(groups);
      repo.findOne.mockResolvedValue(makeSettlement());

      await expect(service.get('settlement-1', 'outsider')).rejects.toBeInstanceOf(NotFoundException);
      await expect(service.get('settlement-1', C.userId)).resolves.toMatchObject({ id: 'settlement-1' });
    });

    it('markAsGatewayPayment: đổi payment_method sang GATEWAY, không qua máy trạng thái và không ghi nhật ký', async () => {
      const { service, repo, ledger } = await buildService();

      await service.markAsGatewayPayment('settlement-1');

      expect(repo.update).toHaveBeenCalledWith({ id: 'settlement-1' }, { paymentMethod: 'GATEWAY' });
      expect(ledger.appendAfterCommit).not.toHaveBeenCalled();
    });
  });
});
