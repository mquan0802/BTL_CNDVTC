import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { ChannelAdapter } from './channels/channel-adapter.interface';
import { NotificationChannelEntity } from './entities/notification-channel.entity';
import { NotificationChannelsService } from './notification-channels.service';

const channel = (over: Partial<NotificationChannelEntity> = {}): NotificationChannelEntity =>
  Object.assign(new NotificationChannelEntity(), {
    id: 'chan-1',
    key: 'PUSH',
    label: 'Thông báo đẩy',
    enabled: true,
    sortOrder: 1,
    ...over
  });

const adapterFor = (key: string): ChannelAdapter => ({ key, isReady: () => true, send: jest.fn() });

describe('NotificationChannelsService', () => {
  let service: NotificationChannelsService;
  let repo: jest.Mocked<Repository<NotificationChannelEntity>>;

  beforeEach(() => {
    repo = {
      find: jest.fn(),
      findOne: jest.fn(),
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn((e: Partial<NotificationChannelEntity>) => Object.assign(new NotificationChannelEntity(), e)),
      save: jest.fn((e) => Promise.resolve(e as NotificationChannelEntity))
    } as unknown as jest.Mocked<Repository<NotificationChannelEntity>>;
    // Có adapter cho PUSH và EMAIL; không có cho ZALO.
    service = new NotificationChannelsService(repo, [adapterFor('PUSH'), adapterFor('EMAIL')]);
  });

  it('listEnabled chỉ lấy kênh đang bật, theo sort_order', async () => {
    repo.find.mockResolvedValue([channel()]);

    await service.listEnabled();

    expect(repo.find).toHaveBeenCalledWith({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  });

  it('listAll lấy cả kênh đang tắt để bật lại được', async () => {
    await service.listAll();

    expect(repo.find).toHaveBeenCalledWith({ order: { sortOrder: 'ASC' } });
  });

  it('QĐ-10: key không có adapter trong mã → 400 NOTIFICATION_CHANNEL_NO_ADAPTER, không ghi gì', async () => {
    await expect(service.create({ key: 'ZALO', label: 'Zalo' })).rejects.toMatchObject({
      errorCode: 'NOTIFICATION_CHANNEL_NO_ADAPTER'
    });
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('key đã tồn tại → 409 NOTIFICATION_CHANNEL_KEY_EXISTS', async () => {
    repo.count.mockResolvedValue(1);

    await expect(service.create({ key: 'EMAIL', label: 'Email' })).rejects.toMatchObject({
      errorCode: 'NOTIFICATION_CHANNEL_KEY_EXISTS',
      status: 409
    });
  });

  it('tạo kênh có adapter: mặc định bật và sort_order 0', async () => {
    await service.create({ key: 'EMAIL', label: 'Email' });

    expect(repo.save).toHaveBeenCalledWith(
      expect.objectContaining({ key: 'EMAIL', label: 'Email', enabled: true, sortOrder: 0 })
    );
  });

  it('update chỉ đổi các trường được gửi, KHÔNG đổi key', async () => {
    repo.findOne.mockResolvedValue(channel());

    await service.update('chan-1', { enabled: false });

    expect(repo.save).toHaveBeenCalledWith(
      expect.objectContaining({ key: 'PUSH', label: 'Thông báo đẩy', enabled: false })
    );
  });

  it('update kênh không tồn tại → 404', async () => {
    repo.findOne.mockResolvedValue(null);

    await expect(service.update('nope', { enabled: false })).rejects.toBeInstanceOf(NotFoundException);
  });
});
