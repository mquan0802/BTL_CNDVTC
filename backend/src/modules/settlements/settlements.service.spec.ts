import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { In } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from 'src/modules/users/users.service';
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
    actualAmount: null,
    paymentMethod: 'MANUAL',
    status: 'AWAITING_CONFIRMATION',
    createdByMemberId: B.memberId,
    confirmedAt: null,
    createdAt: new Date('2026-10-02T00:00:00Z'),
    ...over
  });
}

/** Chạy thunk mà service đã đưa cho notifyAfterCommit và trả danh sách thông báo nó dựng ra. */
export async function builtNotifications(
  notifications: { notifyAfterCommit: jest.Mock<void, [() => Promise<EnqueueInput[]>]> },
  callIndex = 0
) {
  const [build] = notifications.notifyAfterCommit.mock.calls[callIndex];
  return build();
}

export async function buildService() {
  const repo = {
    create: jest.fn((v: Partial<SettlementEntity>) => Object.assign(new SettlementEntity(), { id: 'new-1', ...v })),
    save: jest.fn((e: SettlementEntity) => Promise.resolve(e)),
    findOne: jest.fn(),
    find: jest.fn().mockResolvedValue([]),
    update: jest.fn(),
    query: jest.fn().mockResolvedValue([])
  };
  const groups = {
    assertGroupWritable: jest.fn().mockResolvedValue(undefined),
    getMembership: jest.fn(),
    getActiveMembers: jest.fn().mockResolvedValue([memberOf(A), memberOf(B), memberOf(C)])
  };
  const balances = { getBalances: jest.fn() };
  const expenses = { lockAllActiveExpenses: jest.fn().mockResolvedValue(2) };
  const ledger = { appendAfterCommit: jest.fn() };
  const notifications = { notifyAfterCommit: jest.fn() };
  const users = {
    getPayoutAccount: jest.fn().mockResolvedValue({ bankCode: 'MB', accountNumber: '0123456789', accountName: 'A' })
  };

  const moduleRef = await Test.createTestingModule({
    providers: [
      SettlementsService,
      { provide: getRepositoryToken(SettlementEntity), useValue: repo },
      { provide: GroupsService, useValue: groups },
      { provide: BalancesService, useValue: balances },
      { provide: ExpensesService, useValue: expenses },
      { provide: LedgerService, useValue: ledger },
      { provide: NotificationsService, useValue: notifications },
      { provide: UsersService, useValue: users }
    ]
  }).compile();

  return { service: moduleRef.get(SettlementsService), repo, groups, balances, expenses, ledger, notifications, users };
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

    it('thanh toán đang mở với người khác tính như đã xong — không cho trả lố qua nhiều cặp', async () => {
      const { service, balances, repo } = await buildService();
      // B nợ 50.000; A được nợ 100.000, C được nợ 50.000. B đang chờ C xác nhận 40.000 → B chỉ còn nợ 10.000.
      balances.getBalances.mockResolvedValue({ [A.memberId]: '100000', [B.memberId]: '-50000', [C.memberId]: '50000' });
      repo.find.mockResolvedValue([
        makeSettlement({ payerMemberId: B.memberId, payeeMemberId: C.memberId, amount: '40000' })
      ]);

      await expect(
        service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '10001' })
      ).rejects.toMatchObject({ errorCode: 'AMOUNT_EXCEEDS_LIMIT', details: { max: '10000' } });
      await expect(
        service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '10000' })
      ).resolves.toMatchObject({ amount: '10000' });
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

    it('QT-18: từ chối khi cặp đã có thanh toán đang mở (PENDING/AWAITING, kiểm cả hai chiều) — không tạo trùng', async () => {
      const { service, balances, repo } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(
        service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '30000' })
      ).rejects.toMatchObject({ errorCode: 'PENDING_REQUEST_EXISTS' });
      await expect(
        service.createSelfPay(memberOf(B), { toMemberId: A.memberId, amount: '30000' })
      ).rejects.toMatchObject({ errorCode: 'PENDING_REQUEST_EXISTS' });
      expect(repo.save).not.toHaveBeenCalled();

      const where = (repo.findOne.mock.calls[0] as [{ where: Record<string, unknown>[] }])[0].where;
      expect(where.map(({ payerMemberId, payeeMemberId }) => [payerMemberId, payeeMemberId])).toEqual([
        [B.memberId, A.memberId],
        [A.memberId, B.memberId]
      ]);
      expect(where[0].status).toEqual(In(['PENDING', 'AWAITING_CONFIRMATION']));
    });
  });

  describe('createSelfPay — người nhận phải nhận được tiền qua QR trước khi mở dòng PENDING', () => {
    it('người nhận chưa thiết lập tài khoản → báo PAYEE_PAYOUT_ACCOUNT_MISSING, không tạo dòng nào', async () => {
      const { service, balances, repo, users } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      users.getPayoutAccount.mockResolvedValue(null);

      await expect(
        service.createSelfPay(memberOf(B), { toMemberId: A.memberId, amount: '30000' })
      ).rejects.toMatchObject({ errorCode: 'PAYEE_PAYOUT_ACCOUNT_MISSING' });
      expect(users.getPayoutAccount).toHaveBeenCalledWith(A.userId);
      expect(repo.save).not.toHaveBeenCalled();
    });

    it('ngân hàng của người nhận không tạo được VietQR → báo UNSUPPORTED_BANK, không tạo dòng nào', async () => {
      const { service, balances, repo, users } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      users.getPayoutAccount.mockResolvedValue({ bankCode: 'KHONG_TON_TAI', accountNumber: '1', accountName: 'A' });

      await expect(
        service.createSelfPay(memberOf(B), { toMemberId: A.memberId, amount: '30000' })
      ).rejects.toMatchObject({ errorCode: 'UNSUPPORTED_BANK' });
      expect(repo.save).not.toHaveBeenCalled();
    });

    it('trả ngoài hệ thống (createManual) không cần tài khoản nhận tiền', async () => {
      const { service, balances, repo, users } = await buildService();
      balances.getBalances.mockResolvedValue(balancesOf);
      users.getPayoutAccount.mockResolvedValue(null);

      await service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '30000' });
      expect(repo.save).toHaveBeenCalled();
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
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_MARKED_PAID,
          actorUserId: B.userId,
          // Phân biệt với trục A (markPaidBySystem) cùng ghi action này (Mục 12.6).
          afterData: expect.objectContaining({ source: 'USER_CLAIM' }) as unknown
        })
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
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_DECLINED,
          afterData: expect.objectContaining({ source: 'USER_CLAIM' }) as unknown
        })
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
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_CANCELLED,
          afterData: expect.objectContaining({ source: 'USER_CLAIM' }) as unknown
        })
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
      // Đường thủ công không có số thực nhận từ ngân hàng — để NULL, số dư rơi về amount (QĐ-G).
      expect(result.actualAmount).toBeNull();
      expect(expenses.lockAllActiveExpenses).toHaveBeenCalledWith(GROUP_ID);
      expect(ledger.appendAfterCommit).toHaveBeenCalledTimes(1);
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_CONFIRMED,
          actorUserId: A.userId,
          // Phân biệt với đối soát ngân hàng (completeSettlement nguồn BANK_NOTIFICATION, Mục 12.6).
          // Một thanh toán = MỘT dòng nhật ký; số khoản chi bị khoá nằm trong afterData, không thành dòng riêng.
          afterData: expect.objectContaining({ source: 'USER_CLAIM', lockedExpenseCount: 2 }) as unknown
        })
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
    it('nhận cả PENDING (sự kiện ngân hàng): ghi actual_amount, amount giữ nguyên số đã yêu cầu (QĐ-G)', async () => {
      const { service, repo, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', amount: '30000' }));

      const result = await service.completeSettlement('settlement-1', '28000', B.userId, 'BANK_NOTIFICATION', {
        bankEventId: 'evt-1'
      });

      expect(result).toMatchObject({ status: 'COMPLETED', amount: '30000', actualAmount: '28000' });
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_CONFIRMED,
          beforeData: expect.objectContaining({ status: 'PENDING', amount: '30000', actualAmount: null }) as unknown,
          afterData: expect.objectContaining({
            status: 'COMPLETED',
            amount: '30000',
            actualAmount: '28000',
            source: 'BANK_NOTIFICATION',
            bankEventId: 'evt-1'
          }) as unknown
        })
      );
    });

    it('truyền actualAmount = null, nguồn USER_CLAIM (xác nhận thủ công) thì actual_amount để NULL, nhật ký ghi đúng nguồn', async () => {
      const { service, repo, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION', amount: '30000' }));

      const result = await service.completeSettlement('settlement-1', null, A.userId, 'USER_CLAIM');

      expect(result).toMatchObject({ status: 'COMPLETED', amount: '30000', actualAmount: null });
      // Khác hẳn ca BANK_NOTIFICATION ở trên — không còn suy ra bằng việc "không truyền ghi chú" (Mục 12.6).
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({ afterData: expect.objectContaining({ source: 'USER_CLAIM' }) as unknown })
      );
    });

    it('khoá khoản chi ACTIVE (FOR UPDATE, theo id) trước khi lưu thanh toán — cùng thứ tự với sửa khoản chi, tránh deadlock', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await service.completeSettlement('settlement-1', null, A.userId, 'USER_CLAIM');

      expect(repo.query).toHaveBeenCalledWith(expect.stringMatching(/ORDER BY id FOR UPDATE/), [GROUP_ID]);
      expect(repo.query.mock.invocationCallOrder[0]).toBeLessThan(repo.save.mock.invocationCallOrder[0]);
    });

    it('từ chối khi đã ở trạng thái cuối', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'COMPLETED' }));

      await expect(service.completeSettlement('settlement-1', '30000', B.userId, 'USER_CLAIM')).rejects.toMatchObject({
        errorCode: 'INVALID_TRANSITION'
      });
    });

    it('từ chối số tiền thực nhận bằng 0', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.completeSettlement('settlement-1', '0', B.userId, 'USER_CLAIM')).rejects.toMatchObject({
        errorCode: 'INVALID_SETTLEMENT_AMOUNT'
      });
    });

    it('khóa khoản chi lỗi thì lỗi lan ra và không ghi nhật ký SETTLEMENT_CONFIRMED', async () => {
      const { service, repo, expenses, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));
      expenses.lockAllActiveExpenses.mockRejectedValue(new Error('boom'));

      await expect(service.completeSettlement('settlement-1', '30000', B.userId, 'USER_CLAIM')).rejects.toThrow('boom');
      expect(ledger.appendAfterCommit).not.toHaveBeenCalled();
    });
  });

  describe('markPaidBySystem (trục A)', () => {
    it('PENDING → AWAITING_CONFIRMATION có khoá dòng, không đụng actual_amount, luôn ghi nguồn BANK_NOTIFICATION dù caller không truyền gì', async () => {
      const { service, repo, ledger } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING' }));

      const result = await service.markPaidBySystem('settlement-1', B.userId);

      expect(result).toMatchObject({ status: 'AWAITING_CONFIRMATION', actualAmount: null });
      expect(repo.findOne).toHaveBeenCalledWith(expect.objectContaining({ lock: { mode: 'pessimistic_write' } }));
      expect(ledger.appendAfterCommit).toHaveBeenCalledWith(
        expect.objectContaining({
          action: LedgerEntryType.SETTLEMENT_MARKED_PAID,
          actorUserId: B.userId,
          afterData: expect.objectContaining({
            status: 'AWAITING_CONFIRMATION',
            source: 'BANK_NOTIFICATION'
          }) as unknown
        })
      );
    });

    it('không ở PENDING thì INVALID_TRANSITION', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

      await expect(service.markPaidBySystem('settlement-1', B.userId)).rejects.toMatchObject({
        errorCode: 'INVALID_TRANSITION'
      });
    });

    it('không thấy thanh toán thì 404', async () => {
      const { service, repo } = await buildService();
      repo.findOne.mockResolvedValue(null);

      await expect(service.markPaidBySystem('khong-co', B.userId)).rejects.toBeInstanceOf(NotFoundException);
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

describe('SettlementsService — thông báo', () => {
  // B là người trả, A là người nhận (xem makeSettlement). groups.getActiveMembers có A, B, C.
  function withMemberships(groups: { getMembership: jest.Mock }) {
    const byUser: Record<string, GroupMemberEntity> = {
      [A.userId]: memberOf(A),
      [B.userId]: memberOf(B),
      [C.userId]: memberOf(C)
    };
    groups.getMembership.mockImplementation((_g: string, userId: string) => Promise.resolve(byUser[userId] ?? null));
  }

  it('createManual → người NHẬN nhận SETTLEMENT_AWAITING_CONFIRMATION', async () => {
    const { service, balances, notifications } = await buildService();
    balances.getBalances.mockResolvedValue({ [A.memberId]: '100000', [B.memberId]: '-50000' });

    await service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '30000' });

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({
        type: 'SETTLEMENT_AWAITING_CONFIRMATION',
        recipientIds: [A.userId],
        body: '30.000đ',
        data: expect.objectContaining({ groupId: GROUP_ID }) as unknown
      })
    ]);
  });

  it('markPaid (người trả báo đã chuyển) → người nhận nhận SETTLEMENT_AWAITING_CONFIRMATION', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

    await service.markPaid('settlement-1', B.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_AWAITING_CONFIRMATION', recipientIds: [A.userId] })
    ]);
  });

  it('markPaidBySystem (ngân hàng báo tiền ra trên máy người trả) → người nhận cũng được báo', async () => {
    const { service, repo, notifications } = await buildService();
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING' }));

    await service.markPaidBySystem('settlement-1', B.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_AWAITING_CONFIRMATION', recipientIds: [A.userId] })
    ]);
  });

  it('confirm → người TRẢ nhận SETTLEMENT_CONFIRMED, đúng một lần dù confirm gọi completeSettlement', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

    await service.confirm('settlement-1', A.userId);

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_CONFIRMED', recipientIds: [B.userId], body: '30.000đ' })
    ]);
  });

  it('completeSettlement từ đối soát ngân hàng cũng báo người trả, với SỐ THỰC NHẬN (actualAmount) chứ không phải số yêu cầu', async () => {
    const { service, repo, notifications } = await buildService();
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', amount: '30000' }));

    await service.completeSettlement('settlement-1', '28000', B.userId, 'BANK_NOTIFICATION');

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_CONFIRMED', recipientIds: [B.userId], body: '28.000đ' })
    ]);
  });

  it('completeSettlement từ đối soát ngân hàng báo CẢ người nhận — họ không tự bấm xác nhận nên chưa biết', async () => {
    const { service, repo, notifications } = await buildService();
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', amount: '30000' }));

    await service.completeSettlement('settlement-1', '28000', A.userId, 'BANK_NOTIFICATION');

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(2);
    expect(await builtNotifications(notifications, 1)).toEqual([
      expect.objectContaining({
        type: 'SETTLEMENT_CONFIRMED',
        recipientIds: [A.userId],
        title: 'Bạn đã nhận được tiền thanh toán',
        body: '28.000đ'
      })
    ]);
  });

  it('người nhận từ chối → người TRẢ nhận SETTLEMENT_REJECTED (đối phương của người thao tác)', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

    await service.decline('settlement-1', A.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_REJECTED', recipientIds: [B.userId] })
    ]);
  });

  it('cancel không phát thông báo nào', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

    await service.cancel('settlement-1', A.userId);

    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('createSelfPay (dòng PENDING chờ QR) không thông báo — chưa có ai đang chờ xác nhận', async () => {
    const { service, balances, notifications } = await buildService();
    balances.getBalances.mockResolvedValue({ [A.memberId]: '100000', [B.memberId]: '-50000' });

    await service.createSelfPay(memberOf(B), { toMemberId: A.memberId, amount: '30000' });

    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });
});
