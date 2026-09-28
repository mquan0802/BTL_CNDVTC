import { InsertEvent, UpdateEvent, DataSource } from 'typeorm';
import { LedgerSubscriber } from './ledger.subscriber';
import { LedgerService } from './ledger.service';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';

const GROUP_ID = '11111111-1111-4111-8111-111111111111';
const OWNER_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const MEMBER_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

function makeGroupMember(override: Partial<GroupMemberEntity> = {}): GroupMemberEntity {
  return Object.assign(new GroupMemberEntity(), {
    id: 'mmmmmmmm-mmmm-4mmm-8mmm-mmmmmmmmmmmm',
    groupId: GROUP_ID,
    userId: MEMBER_ID,
    role: 'MEMBER',
    joinedAt: new Date(),
    leftAt: null,
    ...override
  });
}

function makeGroup(override: Partial<GroupEntity> = {}): GroupEntity {
  return Object.assign(new GroupEntity(), {
    id: GROUP_ID,
    name: 'Test Group',
    avatarUrl: null,
    status: 'ACTIVE',
    currencyCode: 'VND',
    createdBy: OWNER_ID,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...override
  });
}

describe('LedgerSubscriber', () => {
  let subscriber: LedgerSubscriber;
  let ledgerService: jest.Mocked<LedgerService>;
  let mockDataSource: Partial<DataSource>;
  let afterInsert: (event: InsertEvent<unknown>) => void;
  let afterUpdate: (event: UpdateEvent<unknown>) => void;

  beforeEach(() => {
    ledgerService = { append: jest.fn().mockResolvedValue(undefined) } as unknown as jest.Mocked<LedgerService>;
    mockDataSource = { subscribers: [] };

    subscriber = new LedgerSubscriber(mockDataSource as DataSource, ledgerService);
    afterInsert = (event) => subscriber.afterInsert(event);
    afterUpdate = (event) => subscriber.afterUpdate(event);
  });

  it('nên tự đăng ký vào DataSource.subscribers', () => {
    expect(mockDataSource.subscribers).toContain(subscriber);
  });

  // ── afterInsert ──────────────────────────────────────────────────────────

  describe('afterInsert', () => {
    it('nên ghi MEMBER_ADDED khi thêm thành viên mới (role=MEMBER)', () => {
      const member = makeGroupMember();
      afterInsert({ entity: member } as InsertEvent<unknown>);

      expect(ledgerService.append.mock.calls).toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.MEMBER_ADDED, groupId: GROUP_ID })
      ]);
    });

    it('không ghi MEMBER_ADDED khi insert OWNER (tạo nhóm)', () => {
      const owner = makeGroupMember({ role: 'OWNER', userId: OWNER_ID });
      afterInsert({ entity: owner } as InsertEvent<unknown>);

      expect(ledgerService.append.mock.calls).not.toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.MEMBER_ADDED })
      ]);
    });

    it('nên ghi GROUP_CREATED khi tạo nhóm mới', () => {
      const group = makeGroup();
      afterInsert({ entity: group } as InsertEvent<unknown>);

      expect(ledgerService.append.mock.calls).toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.GROUP_CREATED, groupId: GROUP_ID, actorUserId: OWNER_ID })
      ]);
    });

    it('không ghi gì nếu entity không phải GroupMemberEntity hay GroupEntity', () => {
      afterInsert({ entity: { random: true } } as InsertEvent<unknown>);
      expect(ledgerService.append.mock.calls).toHaveLength(0);
    });
  });

  // ── afterUpdate ──────────────────────────────────────────────────────────

  describe('afterUpdate', () => {
    it('nên ghi MEMBER_REMOVED khi leftAt chuyển từ null sang có giá trị', () => {
      const member = makeGroupMember({ leftAt: new Date() });
      const databaseEntity = makeGroupMember({ leftAt: null });
      afterUpdate({ entity: member, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.MEMBER_REMOVED, groupId: GROUP_ID })
      ]);
    });

    it('không ghi MEMBER_REMOVED nếu leftAt vẫn null', () => {
      const member = makeGroupMember({ leftAt: null });
      const databaseEntity = makeGroupMember({ leftAt: null });
      afterUpdate({ entity: member, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toHaveLength(0);
    });

    it('không ghi MEMBER_REMOVED lần nữa nếu thành viên đã rời từ trước (save lại vì lý do khác)', () => {
      const leftAt = new Date();
      const member = makeGroupMember({ leftAt });
      const databaseEntity = makeGroupMember({ leftAt });
      afterUpdate({ entity: member, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toHaveLength(0);
    });

    it('nên ghi GROUP_ARCHIVED khi nhóm chuyển từ ACTIVE sang ARCHIVED', () => {
      const group = makeGroup({ status: 'ARCHIVED' });
      const databaseEntity = makeGroup({ status: 'ACTIVE' });
      afterUpdate({ entity: group, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.GROUP_ARCHIVED, groupId: GROUP_ID })
      ]);
    });

    it('nên ghi GROUP_UNARCHIVED khi nhóm chuyển từ ARCHIVED sang ACTIVE', () => {
      const group = makeGroup({ status: 'ACTIVE' });
      const databaseEntity = makeGroup({ status: 'ARCHIVED' });
      afterUpdate({ entity: group, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toContainEqual([
        expect.objectContaining({ action: LedgerEntryType.GROUP_UNARCHIVED, groupId: GROUP_ID })
      ]);
    });

    it('không ghi gì nếu status không đổi (ví dụ chỉ đổi tên/avatar)', () => {
      const group = makeGroup({ status: 'ACTIVE', name: 'Tên mới' });
      const databaseEntity = makeGroup({ status: 'ACTIVE', name: 'Tên cũ' });
      afterUpdate({ entity: group, databaseEntity } as unknown as UpdateEvent<unknown>);

      expect(ledgerService.append.mock.calls).toHaveLength(0);
    });

    it('không ghi gì nếu entity là undefined', () => {
      afterUpdate({ entity: undefined } as UpdateEvent<unknown>);
      expect(ledgerService.append.mock.calls).toHaveLength(0);
    });
  });
});
