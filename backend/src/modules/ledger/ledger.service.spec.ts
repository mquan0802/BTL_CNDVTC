import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';
import { LedgerService } from './ledger.service';

const GROUP_ID = '11111111-1111-4111-8111-111111111111';
const ACTOR_A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ACTOR_B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

const mockEntry = (override: Partial<LedgerEntryEntity> = {}): LedgerEntryEntity =>
  ({
    id: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    groupId: GROUP_ID,
    actorId: ACTOR_A,
    type: LedgerEntryType.EXPENSE_CREATED,
    meta: null,
    createdAt: new Date('2024-01-01T00:00:00Z'),
    ...override
  }) as LedgerEntryEntity;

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
        actorId: ACTOR_A,
        type: LedgerEntryType.EXPENSE_CREATED
      });

      expect(repoCreate).toHaveBeenCalledWith({
        groupId: GROUP_ID,
        actorId: ACTOR_A,
        type: LedgerEntryType.EXPENSE_CREATED,
        meta: null
      });
      expect(repoSave).toHaveBeenCalledWith(entry);
      expect(result).toEqual(entry);
    });

    it('nên lưu kèm meta khi được truyền vào', async () => {
      const meta = { expenseId: 'xxx' };
      const entry = mockEntry({ meta });
      repoCreate.mockReturnValue(entry);
      repoSave.mockResolvedValue(entry);

      await service.append({
        groupId: GROUP_ID,
        actorId: ACTOR_A,
        type: LedgerEntryType.EXPENSE_CREATED,
        meta
      });

      expect(repoCreate).toHaveBeenCalledWith(expect.objectContaining({ meta }));
    });
  });

  // ── findAll ───────────────────────────────────────────────────────────────

  describe('findAll', () => {
    it('nên trả về tất cả bản ghi của nhóm, kể cả của actor khác', async () => {
      const entryByA = mockEntry({ actorId: ACTOR_A });
      const entryByB = mockEntry({ id: 'ffffffff-ffff-4fff-8fff-ffffffffffff', actorId: ACTOR_B });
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
      // Bản ghi của ACTOR_B cũng được trả về (không lọc theo actorId)
      expect(result.items.some((e) => e.actorId === ACTOR_B)).toBe(true);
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
});
