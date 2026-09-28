/* eslint-disable @typescript-eslint/unbound-method, @typescript-eslint/no-unsafe-assignment */
import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from '../../../common/exceptions/business.exception';
import { GroupErrorCode } from '../constants/group-error-code.constant';
import { GroupMemberEntity } from '../entities/group-member.entity';
import { GroupSettingsEntity } from '../entities/group-settings.entity';
import { GroupEntity } from '../entities/group.entity';
import { GroupsService } from '../groups.service';
import { GroupInviteEntity } from './entities/group-invite.entity';
import { GroupInvitesService, INVITE_DEEP_LINK_PREFIX } from './group-invites.service';
import { JoinRequestsService } from './join-requests.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: () => jest.fn()
}));

const DAY_MS = 24 * 60 * 60 * 1000;

function makeInvite(overrides: Partial<GroupInviteEntity> = {}): GroupInviteEntity {
  return Object.assign(new GroupInviteEntity(), {
    id: 'invite-1',
    groupId: 'group-1',
    type: 'LINK' as const,
    token: 'tok-1',
    expiresAt: null,
    revokedAt: null,
    createdBy: 'owner-1',
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    ...overrides
  });
}

describe('GroupInvitesService', () => {
  let service: GroupInvitesService;
  let inviteRepo: jest.Mocked<Repository<GroupInviteEntity>>;
  let groupRepo: jest.Mocked<Repository<GroupEntity>>;
  let memberRepo: jest.Mocked<Repository<GroupMemberEntity>>;
  let groupsService: jest.Mocked<Pick<GroupsService, 'addMember' | 'getSettings'>>;
  let joinRequests: jest.Mocked<Pick<JoinRequestsService, 'create' | 'markApprovedOnDirectJoin'>>;

  beforeEach(() => {
    inviteRepo = {
      findOne: jest.fn().mockResolvedValue(null),
      find: jest.fn().mockResolvedValue([]),
      create: jest.fn((data: Partial<GroupInviteEntity>) => Object.assign(new GroupInviteEntity(), data)),
      save: jest.fn((entity: GroupInviteEntity) =>
        Promise.resolve(Object.assign(entity, { id: entity.id ?? 'invite-new', createdAt: new Date() }))
      ),
      update: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupInviteEntity>>;
    groupRepo = {
      findOne: jest.fn().mockResolvedValue({ id: 'group-1', name: 'Đà Lạt', avatarUrl: null })
    } as unknown as jest.Mocked<Repository<GroupEntity>>;
    memberRepo = { count: jest.fn().mockResolvedValue(4) } as unknown as jest.Mocked<Repository<GroupMemberEntity>>;
    groupsService = {
      addMember: jest.fn(),
      getSettings: jest.fn().mockResolvedValue({ groupId: 'group-1', joinApproval: 'REQUIRED' })
    };
    joinRequests = {
      create: jest.fn().mockResolvedValue({ id: 'req-1' }),
      markApprovedOnDirectJoin: jest.fn()
    };

    service = new GroupInvitesService(
      inviteRepo,
      groupRepo,
      memberRepo,
      groupsService as unknown as GroupsService,
      joinRequests as unknown as JoinRequestsService
    );
  });

  afterEach(() => jest.restoreAllMocks());

  describe('deep link', () => {
    it('trả link đang dùng nếu đã có, không tạo mới', async () => {
      inviteRepo.findOne.mockResolvedValue(makeInvite({ token: 'existing' }));

      const result = await service.getOrCreateLink('group-1', 'user-1');

      expect(result).toEqual({ token: 'existing', deepLink: `${INVITE_DEEP_LINK_PREFIX}existing`, expiresAt: null });
      expect(inviteRepo.save).not.toHaveBeenCalled();
    });

    it('tạo link mới với token ngẫu nhiên khi nhóm chưa có', async () => {
      const result = await service.getOrCreateLink('group-1', 'user-1');

      expect(inviteRepo.save).toHaveBeenCalledWith(
        expect.objectContaining({ groupId: 'group-1', type: 'LINK', expiresAt: null, createdBy: 'user-1' })
      );
      expect(result.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
      expect(result.deepLink).toBe(`${INVITE_DEEP_LINK_PREFIX}${result.token}`);
    });

    it('tạo lại link → thu hồi link đang dùng rồi tạo link mới', async () => {
      const result = await service.rotateLink('group-1', 'owner-1');

      expect(inviteRepo.update).toHaveBeenCalledWith(
        { groupId: 'group-1', type: 'LINK', revokedAt: expect.anything() },
        { revokedAt: expect.any(Date) }
      );
      expect(inviteRepo.save).toHaveBeenCalledWith(expect.objectContaining({ type: 'LINK', expiresAt: null }));
      expect(result.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    });

    it('tạo lại link có đặt hạn dùng', async () => {
      const expiresAt = new Date(Date.now() + DAY_MS);

      const result = await service.rotateLink('group-1', 'owner-1', expiresAt);

      expect(inviteRepo.save).toHaveBeenCalledWith(expect.objectContaining({ type: 'LINK', expiresAt }));
      expect(result.expiresAt).toEqual(expiresAt);
    });

    it('tạo lại link với hạn ở quá khứ → từ chối', async () => {
      await expect(service.rotateLink('group-1', 'owner-1', new Date(Date.now() - 1000))).rejects.toMatchObject({
        errorCode: 'LINK_EXPIRY_INVALID'
      });
      expect(inviteRepo.update).not.toHaveBeenCalled();
    });

    it('link cũ sau khi tạo lại (đã thu hồi) → xem trước bị từ chối', async () => {
      inviteRepo.findOne.mockResolvedValue(makeInvite({ revokedAt: new Date() }));

      await expect(service.preview('tok-1')).rejects.toMatchObject({ errorCode: 'INVITE_INVALID' });
    });
  });

  describe('mã QR', () => {
    it('tạo mã QR với hạn hợp lệ, qrPayload là deep link', async () => {
      const expiresAt = new Date(Date.now() + DAY_MS);

      const result = await service.createQr('group-1', 'owner-1', expiresAt);

      expect(inviteRepo.save).toHaveBeenCalledWith(expect.objectContaining({ type: 'QR', expiresAt }));
      expect(result.qrPayload).toBe(`${INVITE_DEEP_LINK_PREFIX}${result.token}`);
      expect(result.status).toBe('ACTIVE');
    });

    it('từ chối hạn ở quá khứ', async () => {
      await expect(service.createQr('group-1', 'owner-1', new Date(Date.now() - 1000))).rejects.toMatchObject({
        errorCode: 'QR_EXPIRY_INVALID'
      });
    });

    it('từ chối hạn quá 30 ngày', async () => {
      await expect(service.createQr('group-1', 'owner-1', new Date(Date.now() + 31 * DAY_MS))).rejects.toMatchObject({
        errorCode: 'QR_EXPIRY_INVALID'
      });
    });

    it('danh sách mã kèm trạng thái ACTIVE / EXPIRED / REVOKED', async () => {
      inviteRepo.find.mockResolvedValue([
        makeInvite({ id: 'a', type: 'QR', expiresAt: new Date(Date.now() + DAY_MS) }),
        makeInvite({ id: 'b', type: 'QR', expiresAt: new Date(Date.now() - DAY_MS) }),
        makeInvite({ id: 'c', type: 'QR', expiresAt: new Date(Date.now() + DAY_MS), revokedAt: new Date() })
      ]);

      const result = await service.listQrs('group-1');

      expect(inviteRepo.find).toHaveBeenCalledWith({
        where: { groupId: 'group-1', type: 'QR' },
        order: { createdAt: 'DESC' }
      });
      expect(result.map((r) => [r.id, r.status])).toEqual([
        ['a', 'ACTIVE'],
        ['b', 'EXPIRED'],
        ['c', 'REVOKED']
      ]);
    });

    it('thu hồi mã QR', async () => {
      const invite = makeInvite({ type: 'QR', expiresAt: new Date(Date.now() + DAY_MS) });
      inviteRepo.findOne.mockResolvedValue(invite);

      await service.revokeQr('group-1', 'invite-1');

      expect(inviteRepo.findOne).toHaveBeenCalledWith({ where: { id: 'invite-1', groupId: 'group-1', type: 'QR' } });
      expect(inviteRepo.save).toHaveBeenCalledWith(expect.objectContaining({ revokedAt: expect.any(Date) }));
    });

    it('thu hồi mã không thuộc nhóm → không tìm thấy', async () => {
      await expect(service.revokeQr('group-1', 'invite-x')).rejects.toThrow(NotFoundException);
    });
  });

  describe('preview', () => {
    it('trả tên, ảnh, số thành viên — không có groupId hay danh sách thành viên', async () => {
      inviteRepo.findOne.mockResolvedValue(makeInvite());

      const result = await service.preview('tok-1');

      expect(result).toEqual({
        type: 'LINK',
        group: { name: 'Đà Lạt', avatarUrl: null, memberCount: 4 },
        expiresAt: null
      });
      expect(JSON.stringify(result)).not.toContain('group-1');
    });

    it('token không tồn tại → INVITE_INVALID', async () => {
      await expect(service.preview('nope')).rejects.toMatchObject({ errorCode: 'INVITE_INVALID' });
    });

    it('mã QR hết hạn → INVITE_INVALID', async () => {
      inviteRepo.findOne.mockResolvedValue(makeInvite({ type: 'QR', expiresAt: new Date(Date.now() - 1000) }));

      await expect(service.preview('tok-1')).rejects.toMatchObject({ errorCode: 'INVITE_INVALID' });
    });
  });

  describe('accept', () => {
    it('nhóm REQUIRED (mặc định) → tạo yêu cầu chờ duyệt, không thêm thành viên, dù là deep link', async () => {
      groupsService.getSettings.mockResolvedValue({
        groupId: 'group-1',
        joinApproval: 'REQUIRED'
      } as GroupSettingsEntity);
      inviteRepo.findOne.mockResolvedValue(makeInvite());

      const result = await service.accept('tok-1', 'user-2');

      expect(joinRequests.create).toHaveBeenCalledWith('group-1', 'user-2');
      expect(groupsService.addMember).not.toHaveBeenCalled();
      expect(result).toEqual({ status: 'PENDING', requestId: 'req-1' });
    });

    it('nhóm REQUIRED → mã QR cũng phải chờ duyệt, không vào thẳng', async () => {
      groupsService.getSettings.mockResolvedValue({
        groupId: 'group-1',
        joinApproval: 'REQUIRED'
      } as GroupSettingsEntity);
      inviteRepo.findOne.mockResolvedValue(makeInvite({ type: 'QR', expiresAt: new Date(Date.now() + DAY_MS) }));

      const result = await service.accept('tok-1', 'user-2');

      expect(groupsService.addMember).not.toHaveBeenCalled();
      expect(result).toEqual({ status: 'PENDING', requestId: 'req-1' });
    });

    it('nhóm AUTO → vào thẳng và dọn yêu cầu đang chờ của người đó, dù là deep link', async () => {
      groupsService.getSettings.mockResolvedValue({ groupId: 'group-1', joinApproval: 'AUTO' } as GroupSettingsEntity);
      inviteRepo.findOne.mockResolvedValue(makeInvite());

      const result = await service.accept('tok-1', 'user-2');

      expect(groupsService.addMember).toHaveBeenCalledWith('group-1', 'user-2', 'user-2');
      expect(joinRequests.markApprovedOnDirectJoin).toHaveBeenCalledWith('group-1', 'user-2');
      expect(result).toEqual({ status: 'JOINED', groupId: 'group-1' });
    });

    it('nhóm AUTO khi người đó đã là thành viên → lỗi rõ ràng từ addMember, không dọn yêu cầu', async () => {
      groupsService.getSettings.mockResolvedValue({ groupId: 'group-1', joinApproval: 'AUTO' } as GroupSettingsEntity);
      inviteRepo.findOne.mockResolvedValue(makeInvite({ type: 'QR', expiresAt: new Date(Date.now() + DAY_MS) }));
      groupsService.addMember.mockRejectedValue(new BusinessException(GroupErrorCode.ALREADY_MEMBER, 'already member'));

      await expect(service.accept('tok-1', 'user-2')).rejects.toMatchObject({
        errorCode: GroupErrorCode.ALREADY_MEMBER
      });
      expect(joinRequests.markApprovedOnDirectJoin).not.toHaveBeenCalled();
    });

    it('nhóm AUTO nhưng đã lưu trữ → từ chối', async () => {
      groupsService.getSettings.mockResolvedValue({ groupId: 'group-1', joinApproval: 'AUTO' } as GroupSettingsEntity);
      inviteRepo.findOne.mockResolvedValue(makeInvite({ type: 'QR', expiresAt: new Date(Date.now() + DAY_MS) }));
      groupsService.addMember.mockRejectedValue(new BusinessException(GroupErrorCode.GROUP_ARCHIVED, 'archived'));

      await expect(service.accept('tok-1', 'user-2')).rejects.toMatchObject({
        errorCode: GroupErrorCode.GROUP_ARCHIVED
      });
    });

    it('QR đã thu hồi → INVITE_INVALID, không thêm thành viên', async () => {
      inviteRepo.findOne.mockResolvedValue(
        makeInvite({ type: 'QR', expiresAt: new Date(Date.now() + DAY_MS), revokedAt: new Date() })
      );

      await expect(service.accept('tok-1', 'user-2')).rejects.toMatchObject({ errorCode: 'INVITE_INVALID' });
      expect(groupsService.addMember).not.toHaveBeenCalled();
    });
  });
});
