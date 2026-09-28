import { METHOD_METADATA } from '@nestjs/common/constants';
import { RequestMethod } from '@nestjs/common';
import { LedgerController } from './ledger.controller';
import { LedgerService } from './ledger.service';

const GROUP_ID = '11111111-1111-4111-8111-111111111111';

function getHandlerMetadata(target: object, propertyKey: string): unknown {
  const descriptor = Object.getOwnPropertyDescriptor(target, propertyKey);
  if (!descriptor || typeof descriptor.value !== 'function') return undefined;
  return Reflect.getMetadata(METHOD_METADATA, descriptor.value as object);
}

describe('LedgerController', () => {
  let controller: LedgerController;
  let ledgerService: jest.Mocked<LedgerService>;
  let getGroupLedger: LedgerController['getGroupLedger'];

  beforeEach(() => {
    ledgerService = {
      append: jest.fn(),
      findAll: jest.fn()
    } as unknown as jest.Mocked<LedgerService>;

    controller = new LedgerController(ledgerService);
    getGroupLedger = (groupId, query) => controller.getGroupLedger(groupId, query);
  });

  // ── QT-10: chỉ tồn tại phương thức GET ──────────────────────────────────

  describe('QT-10 — bất biến: chỉ GET tồn tại trên /:id/ledger', () => {
    it('getGroupLedger phải là HTTP GET', () => {
      const proto = Object.getPrototypeOf(controller) as Record<string, unknown>;
      const method = getHandlerMetadata(proto, 'getGroupLedger');
      expect(method).toBe(RequestMethod.GET);
    });

    it('controller không có phương thức tạo bản ghi qua HTTP (không có POST/PATCH/DELETE)', () => {
      // Lấy danh sách tất cả handler trong controller
      const proto = Object.getPrototypeOf(controller) as Record<string, unknown>;
      const handlers = Object.getOwnPropertyNames(proto).filter(
        (name) => name !== 'constructor' && typeof proto[name] === 'function'
      );

      // Kiểm tra từng handler — không có PATCH, POST, DELETE nào được bind
      for (const handlerName of handlers) {
        const method = getHandlerMetadata(proto, handlerName);
        if (method !== undefined) {
          expect([RequestMethod.GET]).toContain(method);
        }
      }
    });
  });

  // ── getGroupLedger ───────────────────────────────────────────────────────

  describe('getGroupLedger', () => {
    it('nên gọi ledgerService.findAll với đúng groupId, limit, offset', async () => {
      const page = { items: [], total: 0, limit: 20, offset: 0 };
      ledgerService.findAll.mockResolvedValue(page);

      const result = await getGroupLedger(GROUP_ID, { limit: 20, offset: 0 });

      expect(ledgerService.findAll.mock.calls).toContainEqual([GROUP_ID, 20, 0]);
      expect(result).toEqual(page);
    });

    it('nên dùng limit/offset mặc định khi query thiếu', async () => {
      const page = { items: [], total: 0, limit: 20, offset: 0 };
      ledgerService.findAll.mockResolvedValue(page);

      await getGroupLedger(GROUP_ID, {});

      expect(ledgerService.findAll.mock.calls).toContainEqual([GROUP_ID, 20, 0]);
    });

    it('nên trả về đúng dữ liệu từ service (kể cả bản ghi của người khác)', async () => {
      const page = {
        items: [
          {
            id: 'e1',
            groupId: GROUP_ID,
            actorUserId: 'user-a',
            action: 'EXPENSE_CREATED',
            targetType: 'expense',
            targetId: 'expense-1',
            beforeData: null,
            afterData: null,
            createdAt: new Date()
          },
          {
            id: 'e2',
            groupId: GROUP_ID,
            actorUserId: 'user-b',
            action: 'MEMBER_ADDED',
            targetType: 'group_member',
            targetId: 'member-1',
            beforeData: null,
            afterData: null,
            createdAt: new Date()
          }
        ],
        total: 2,
        limit: 20,
        offset: 0
      };
      ledgerService.findAll.mockResolvedValue(page as never);

      const result = await getGroupLedger(GROUP_ID, { limit: 20, offset: 0 });

      expect(result.items).toHaveLength(2);
      expect(result.items[1].actorUserId).toBe('user-b'); // bản ghi của người khác vẫn trả về
    });
  });
});
