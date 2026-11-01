import { Logger } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { runOnTransactionCommit } from 'typeorm-transactional';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';
import { LedgerService } from './ledger.service';

jest.mock('typeorm-transactional', () => ({ runOnTransactionCommit: jest.fn() }));
const mockedRunOnCommit = runOnTransactionCommit as jest.MockedFunction<typeof runOnTransactionCommit>;

const GROUP_ID = '11111111-1111-4111-8111-111111111111';
const ACTOR_A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ACTOR_B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const EXPENSE_ID = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';

const mockEntry = (override: Partial<LedgerEntryEntity> = {}): LedgerEntryEntity => ({
  id: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  groupId: GROUP_ID,
  actorUserId: ACTOR_A,
  action: LedgerEntryType.EXPENSE_CREATED,
  targetType: 'expense',
  targetId: EXPENSE_ID,
  beforeData: null,
  afterData: null,
  createdAt: new Date('2024-01-01T00:00:00Z'),
  ...override
});

describe('LedgerService', () => {
  let service: LedgerService;
  let repoCreate: jest.Mock;
  let repoSave: jest.Mock;
  let repoFindAndCount: jest.Mock;

  beforeEach(async () => {
    repoCreate = jest.fn();
    repoSave = jest.fn();
    repoFindAndCount = jest.fn();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        LedgerService,
        {
          provide: getRepositoryToken(LedgerEntryEntity),
          useValue: {
            create: repoCreate,
            save: repoSave,
            findAndCount: repoFindAndCount
          }
        }
      ]
    }).compile();

    service = module.get<LedgerService>(LedgerService);
  });

  // ── append ────────────────────────────────────────────────────────────────

  describe('append', () => {
    it('nên tạo và lưu bản ghi mới', async () => {
      const entry = mockEntry();
      repoCreate.mockReturnValue(entry);
      repoSave.mockResolvedValue(entry);

      const result = await service.append({
        groupId: GROUP_ID,
        actorUserId: ACTOR_A,
        action: LedgerEntryType.EXPENSE_CREATED,
        targetType: 'expense',
        targetId: EXPENSE_ID
      });

      expect(repoCreate).toHaveBeenCalledWith({
        groupId: GROUP_ID,
        actorUserId: ACTOR_A,
        action: LedgerEntryType.EXPENSE_CREATED,
        targetType: 'expense',
        targetId: EXPENSE_ID,
        beforeData: null,
        afterData: null
      });
      expect(repoSave).toHaveBeenCalledWith(entry);
      expect(result).toEqual(entry);
    });

    it('nên lưu kèm beforeData/afterData khi được truyền vào', async () => {
      const afterData = { amount: '100000' };
      const entry = mockEntry({ afterData });
      repoCreate.mockReturnValue(entry);
      repoSave.mockResolvedValue(entry);

      await service.append({
        groupId: GROUP_ID,
        actorUserId: ACTOR_A,
        action: LedgerEntryType.EXPENSE_CREATED,
        targetType: 'expense',
        targetId: EXPENSE_ID,
        afterData
      });

      expect(repoCreate).toHaveBeenCalledWith(expect.objectContaining({ afterData }));
    });
  });

  // ── appendSafe ───────────────────────────────────────────────────────────

  describe('appendSafe', () => {
    it('không throw và không chặn luồng gọi nếu append lỗi', () => {
      repoCreate.mockReturnValue(mockEntry());
      repoSave.mockRejectedValue(new Error('DB tạm thời không kết nối được'));

      expect(() =>
        service.appendSafe({
          groupId: GROUP_ID,
          actorUserId: ACTOR_A,
          action: LedgerEntryType.EXPENSE_CREATED,
          targetType: 'expense',
          targetId: EXPENSE_ID
        })
      ).not.toThrow();
    });

    it('vẫn ghi bình thường khi append thành công', async () => {
      const entry = mockEntry();
      repoCreate.mockReturnValue(entry);
      repoSave.mockResolvedValue(entry);

      service.appendSafe({
        groupId: GROUP_ID,
        actorUserId: ACTOR_A,
        action: LedgerEntryType.EXPENSE_CREATED,
        targetType: 'expense',
        targetId: EXPENSE_ID
      });
      await Promise.resolve();

      expect(repoSave).toHaveBeenCalledWith(entry);
    });
  });

  // ── findAll ───────────────────────────────────────────────────────────────

  describe('findAll', () => {
    it('nên trả về tất cả bản ghi của nhóm, kể cả của actor khác', async () => {
      const entryByA = mockEntry({ actorUserId: ACTOR_A });
      const entryByB = mockEntry({ id: 'ffffffff-ffff-4fff-8fff-ffffffffffff', actorUserId: ACTOR_B });
      repoFindAndCount.mockResolvedValue([[entryByA, entryByB], 2]);

      const result = await service.findAll(GROUP_ID, 20, 0);

      expect(repoFindAndCount).toHaveBeenCalledWith({
        where: { groupId: GROUP_ID },
        order: { createdAt: 'DESC' },
        take: 20,
        skip: 0
      });
      expect(result.total).toBe(2);
      expect(result.items).toHaveLength(2);
      // Bản ghi của ACTOR_B cũng được trả về (không lọc theo actorUserId)
      expect(result.items.some((e) => e.actorUserId === ACTOR_B)).toBe(true);
    });

    it('nên trả về page rỗng nếu chưa có bản ghi', async () => {
      repoFindAndCount.mockResolvedValue([[], 0]);

      const result = await service.findAll(GROUP_ID, 20, 0);

      expect(result.total).toBe(0);
      expect(result.items).toEqual([]);
    });

    it('nên truyền đúng limit/offset cho repository', async () => {
      repoFindAndCount.mockResolvedValue([[], 0]);

      await service.findAll(GROUP_ID, 10, 30);

      expect(repoFindAndCount).toHaveBeenCalledWith(expect.objectContaining({ take: 10, skip: 30 }));
    });
  });

  // ── appendAfterCommit ────────────────────────────────────────────────────

  describe('appendAfterCommit', () => {
    const payload = {
      groupId: GROUP_ID,
      actorUserId: ACTOR_A,
      action: LedgerEntryType.SETTLEMENT_CREATED,
      targetType: 'settlement',
      targetId: EXPENSE_ID
    };

    beforeEach(() => {
      mockedRunOnCommit.mockReset();
      repoCreate.mockReturnValue(mockEntry());
      repoSave.mockResolvedValue(mockEntry());
    });

    it('trong transaction: hoãn việc ghi đến sau commit', () => {
      let onCommit: (() => void) | undefined;
      mockedRunOnCommit.mockImplementation((cb) => {
        onCommit = cb;
      });

      service.appendAfterCommit(payload);

      expect(repoSave).not.toHaveBeenCalled();
      onCommit?.();
      expect(repoSave).toHaveBeenCalledTimes(1);
    });

    it('ngoài transaction: runOnTransactionCommit ném lỗi thì ghi ngay', () => {
      mockedRunOnCommit.mockImplementation(() => {
        throw new Error('No hook manager found in context. Are you using @Transactional()?');
      });

      service.appendAfterCommit(payload);

      expect(repoSave).toHaveBeenCalledTimes(1);
    });

    it('ghi nhật ký lỗi thì không ném ra ngoài, chỉ log', async () => {
      const logSpy = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
      mockedRunOnCommit.mockImplementation((cb) => cb());
      repoSave.mockRejectedValue(new Error('db down'));

      expect(() => service.appendAfterCommit(payload)).not.toThrow();
      await new Promise((resolve) => setImmediate(resolve));

      expect(logSpy).toHaveBeenCalled();
      logSpy.mockRestore();
    });
  });
});
