/* eslint-disable @typescript-eslint/unbound-method */
import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from '../../common/exceptions/business.exception';
import { ShareChannelEntity } from './entities/share-channel.entity';
import { ShareChannelsService } from './share-channels.service';

function makeChannel(overrides: Partial<ShareChannelEntity> = {}): ShareChannelEntity {
  return Object.assign(new ShareChannelEntity(), {
    id: 'chan-1',
    key: 'sms',
    label: 'SMS / Tin nhắn',
    iconUrl: null,
    launchType: 'url_template' as const,
    urlTemplate: 'sms:?body={link}',
    enabled: true,
    sortOrder: 1,
    ...overrides
  });
}

function expectErrorCode(promise: Promise<unknown>, errorCode: string) {
  return expect(promise).rejects.toMatchObject({ errorCode });
}

describe('ShareChannelsService', () => {
  let service: ShareChannelsService;
  let repo: jest.Mocked<Repository<ShareChannelEntity>>;

  beforeEach(() => {
    repo = {
      find: jest.fn(),
      findOne: jest.fn(),
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn((entity: Partial<ShareChannelEntity>) => Object.assign(new ShareChannelEntity(), entity)),
      save: jest.fn((entity) => Promise.resolve(entity as ShareChannelEntity))
    } as unknown as jest.Mocked<Repository<ShareChannelEntity>>;
    service = new ShareChannelsService(repo);
  });

  it('listEnabled chỉ lấy kênh đang bật, sắp theo sort_order', async () => {
    repo.find.mockResolvedValue([makeChannel()]);

    await service.listEnabled();

    expect(repo.find).toHaveBeenCalledWith({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  });

  it('listAll lấy mọi kênh kể cả đang tắt, sắp theo sort_order', async () => {
    repo.find.mockResolvedValue([makeChannel({ enabled: false })]);

    await service.listAll();

    expect(repo.find).toHaveBeenCalledWith({ order: { sortOrder: 'ASC' } });
  });

  it('tạo kênh url_template hợp lệ, mặc định enabled=true', async () => {
    const result = await service.create({
      key: 'telegram',
      label: 'Telegram',
      launchType: 'url_template',
      urlTemplate: 'https://t.me/share/url?url={link}'
    });

    expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ key: 'telegram', enabled: true, sortOrder: 0 }));
    expect(result.key).toBe('telegram');
  });

  it('từ chối tạo kênh trùng key', async () => {
    repo.count.mockResolvedValue(1);

    await expectErrorCode(
      service.create({ key: 'sms', label: 'SMS', launchType: 'system_share' }),
      'SHARE_CHANNEL_KEY_EXISTS'
    );
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('từ chối url_template không chứa {link}', async () => {
    await expectErrorCode(
      service.create({ key: 'x', label: 'X', launchType: 'url_template', urlTemplate: 'https://x.com/share' }),
      'SHARE_CHANNEL_TEMPLATE_MISSING_LINK'
    );
  });

  it('từ chối copy_then_open thiếu mẫu URL', async () => {
    await expectErrorCode(
      service.create({ key: 'zalo2', label: 'Zalo 2', launchType: 'copy_then_open' }),
      'SHARE_CHANNEL_TEMPLATE_REQUIRED'
    );
  });

  it('từ chối scheme javascript: dù có {link}', async () => {
    await expectErrorCode(
      service.create({ key: 'bad', label: 'Bad', launchType: 'url_template', urlTemplate: 'JavaScript:alert({link})' }),
      'SHARE_CHANNEL_SCHEME_NOT_ALLOWED'
    );
  });

  it('system_share bỏ qua mẫu URL (lưu null)', async () => {
    await service.create({ key: 'other2', label: 'Khác', launchType: 'system_share', urlTemplate: 'ignored' });

    expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ urlTemplate: null }));
  });

  it('update chỉ đổi các trường được gửi', async () => {
    repo.findOne.mockResolvedValue(makeChannel());

    const result = await service.update('chan-1', { enabled: false });

    expect(result).toMatchObject({ enabled: false, label: 'SMS / Tin nhắn', urlTemplate: 'sms:?body={link}' });
  });

  it('update kiểm tra lại dữ liệu sau khi gộp — đổi sang url_template mà mẫu cũ thiếu {link}', async () => {
    repo.findOne.mockResolvedValue(makeChannel({ key: 'zalo', launchType: 'copy_then_open', urlTemplate: 'zalo://' }));

    await expectErrorCode(
      service.update('chan-1', { launchType: 'url_template' }),
      'SHARE_CHANNEL_TEMPLATE_MISSING_LINK'
    );
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('update báo không tìm thấy khi id không tồn tại', async () => {
    repo.findOne.mockResolvedValue(null);

    await expect(service.update('missing', { enabled: true })).rejects.toThrow(NotFoundException);
  });

  it('lỗi kiểm tra dữ liệu là BusinessException để mobile đọc được errorCode', async () => {
    await expect(
      service.create({ key: 'y', label: 'Y', launchType: 'url_template', urlTemplate: 'https://y.com' })
    ).rejects.toBeInstanceOf(BusinessException);
  });
});
