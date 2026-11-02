import { InsertEvent, DataSource } from 'typeorm';
import { LedgerSubscriber } from './ledger.subscriber';
import { LedgerService } from './ledger.service';
import { GroupMemberEntity } from '../groups/entities/group-member.entity';
import { GroupEntity } from '../groups/entities/group.entity';
import { LedgerEntryType } from './enums/ledger-entry-type.enum';

const GROUP_ID = '11111111-1111-4111-8111-111111111111';
const OWNER_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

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
  let ledgerService: jest.Mocked<Pick<LedgerService, 'append'>>;
  let mockDataSource: Partial<DataSource>;
  let afterInsert: (event: InsertEvent<unknown>) => Promise<void>;

  beforeEach(() => {
    ledgerService = { append: jest.fn() };
    mockDataSource = { subscribers: [] };

    subscriber = new LedgerSubscriber(mockDataSource as DataSource, ledgerService as unknown as LedgerService);
    afterInsert = (event) => subscriber.afterInsert(event);
  });

  it('nên tự đăng ký vào DataSource.subscribers', () => {
    expect(mockDataSource.subscribers).toContain(subscriber);
  });

  describe('afterInsert', () => {
    it('nên ghi GROUP_CREATED khi tạo nhóm mới', async () => {
      const group = makeGroup();
      await afterInsert({ entity: group } as InsertEvent<unknown>);

      expect(ledgerService.append).toHaveBeenCalledWith(
        expect.objectContaining({ action: LedgerEntryType.GROUP_CREATED, groupId: GROUP_ID, actorUserId: OWNER_ID })
      );
    });

    it('không ghi gì nếu entity không phải GroupEntity (VD GroupMemberEntity — ghi tường minh ở groups.service.ts)', async () => {
      const member = Object.assign(new GroupMemberEntity(), {
        id: 'm1',
        groupId: GROUP_ID,
        userId: 'u1',
        role: 'MEMBER'
      });
      await afterInsert({ entity: member } as InsertEvent<unknown>);

      expect(ledgerService.append).not.toHaveBeenCalled();
    });

    it('không ghi gì nếu entity không rõ loại', async () => {
      await afterInsert({ entity: { random: true } } as InsertEvent<unknown>);
      expect(ledgerService.append).not.toHaveBeenCalled();
    });
  });
});
