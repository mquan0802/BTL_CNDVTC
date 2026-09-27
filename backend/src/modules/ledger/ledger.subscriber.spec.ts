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
  return {
    id: 'mmmmmmmm-mmmm-4mmm-8mmm-mmmmmmmmmmmm',
    groupId: GROUP_ID,
    userId: MEMBER_ID,
    role: 'MEMBER',
    joinedAt: new Date(),
    leftAt: null,
    ...override
  } as GroupMemberEntity;
}

function makeGroup(override: Partial<GroupEntity> = {}): GroupEntity {
  return {
    id: GROUP_ID,
    name: 'Test Group',
    avatarUrl: null,
    status: 'ACTIVE',
    currencyCode: 'VND',
    createdBy: OWNER_ID,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...override
  } as GroupEntity;
}

describe('LedgerSubscriber', () => {
  let subscriber: LedgerSubscriber;
  let ledgerService: jest.Mocked<LedgerService>;
  let mockDataSource: Partial<DataSource>;

  beforeEach(() => {
    ledgerService = { append: jest.fn().mockResolvedValue(undefined) } as unknown as jest.Mocked<LedgerService>;
    mockDataSource = { subscribers: [] };

    subscriber = new LedgerSubscriber(mockDataSource as DataSource, ledgerService);
  });

  it('nên tự đăng ký vào DataSource.subscribers', () => {
    expect(mockDataSource.subscribers).toContain(subscriber);
  });

  // ── afterInsert ──────────────────────────────────────────────────────────

  describe('afterInsert', () => {
    it('nên ghi MEMBER_ADDED khi thêm thành viên mới (role=MEMBER)', () => {
      const member = makeGroupMember();
      subscriber.afterInsert({ entity: member } as InsertEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.MEMBER_ADDED, groupId: GROUP_ID })
      );
    });

    it('không ghi MEMBER_ADDED khi insert OWNER (tạo nhóm)', () => {
      const owner = makeGroupMember({ role: 'OWNER', userId: OWNER_ID });
      subscriber.afterInsert({ entity: owner } as InsertEvent<unknown>);

      expect(ledgerService.append).not.toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.MEMBER_ADDED })
      );
    });

    it('nên ghi GROUP_CREATED khi tạo nhóm mới', () => {
      const group = makeGroup();
      subscriber.afterInsert({ entity: group } as InsertEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.GROUP_CREATED, groupId: GROUP_ID, actorId: OWNER_ID })
      );
    });

    it('không ghi gì nếu entity không phải GroupMemberEntity hay GroupEntity', () => {
      subscriber.afterInsert({ entity: { random: true } } as InsertEvent<unknown>);
      expect(ledgerService.append).not.toHaveBeenCalled();
    });
  });

  // ── afterUpdate ──────────────────────────────────────────────────────────

  describe('afterUpdate', () => {
    it('nên ghi MEMBER_REMOVED khi leftAt được set', () => {
      const member = makeGroupMember({ leftAt: new Date() });
      subscriber.afterUpdate({ entity: member } as UpdateEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.MEMBER_REMOVED, groupId: GROUP_ID })
      );
    });

    it('không ghi MEMBER_REMOVED nếu leftAt vẫn null', () => {
      const member = makeGroupMember({ leftAt: null });
      subscriber.afterUpdate({ entity: member } as UpdateEvent<unknown>);

      expect(ledgerService.append).not.toHaveBeenCalled();
    });

    it('nên ghi GROUP_ARCHIVED khi nhóm chuyển sang ARCHIVED', () => {
      const group = makeGroup({ status: 'ARCHIVED' });
      subscriber.afterUpdate({ entity: group } as UpdateEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.GROUP_ARCHIVED, groupId: GROUP_ID })
      );
    });

    it('nên ghi GROUP_UNARCHIVED khi nhóm chuyển sang ACTIVE', () => {
      const group = makeGroup({ status: 'ACTIVE' });
      subscriber.afterUpdate({ entity: group } as UpdateEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ type: LedgerEntryType.GROUP_UNARCHIVED, groupId: GROUP_ID })
      );
    });

    it('không ghi gì nếu entity là undefined', () => {
      subscriber.afterUpdate({ entity: undefined } as UpdateEvent<unknown>);
      expect(ledgerService.append).not.toHaveBeenCalled();
    });
  });
});
