import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { Repository } from 'typeorm';
import appColors from '../../../../contracts/app-colors.json';
import { APP_PRIMARY_COLORS, AppSettingsService } from './app-settings.service';
import { UpdateAppSettingsDto } from './dto/update-app-settings.dto';
import { AppSettingsEntity } from './entities/app-settings.entity';

function makeSettings(overrides: Partial<AppSettingsEntity> = {}): AppSettingsEntity {
  return Object.assign(new AppSettingsEntity(), {
    id: 1,
    appName: 'Quản lý chi tiêu nhóm',
    logoUrl: null,
    primaryColor: '#4CAF50',
    updatedAt: new Date('2026-11-01T00:00:00Z'),
    ...overrides
  });
}

const errorsOf = (body: object) => validate(plainToInstance(UpdateAppSettingsDto, body));

describe('APP_PRIMARY_COLORS', () => {
  it('khớp contracts/app-colors.json — mobile đọc cùng tệp này', () => {
    expect(APP_PRIMARY_COLORS).toEqual(appColors.map((c) => c.hex));
  });
});

describe('UpdateAppSettingsDto', () => {
  it('chấp nhận body rỗng và từng trường hợp lệ', async () => {
    expect(await errorsOf({})).toHaveLength(0);
    expect(await errorsOf({ appName: 'Chia Tiền', logoUrl: 'https://res.cloudinary.com/x/logo.png' })).toHaveLength(0);
    expect(await errorsOf({ primaryColor: '#EC407A' })).toHaveLength(0);
    expect(await errorsOf({ logoUrl: null })).toHaveLength(0);
  });

  it('từ chối màu ngoài bảng, kể cả viết thường', async () => {
    expect(await errorsOf({ primaryColor: '#123456' })).not.toHaveLength(0);
    expect(await errorsOf({ primaryColor: '#4caf50' })).not.toHaveLength(0);
  });

  it('từ chối tên rỗng (sau khi cắt khoảng trắng), quá 50 ký tự hoặc null', async () => {
    expect(await errorsOf({ appName: '   ' })).not.toHaveLength(0);
    expect(await errorsOf({ appName: 'a'.repeat(51) })).not.toHaveLength(0);
    expect(await errorsOf({ appName: null })).not.toHaveLength(0);
    expect(await errorsOf({ primaryColor: null })).not.toHaveLength(0);
  });

  it('cắt khoảng trắng hai đầu tên', () => {
    expect(plainToInstance(UpdateAppSettingsDto, { appName: '  Chia Tiền ' }).appName).toBe('Chia Tiền');
  });

  it('từ chối logo không phải https', async () => {
    expect(await errorsOf({ logoUrl: 'http://example.com/a.png' })).not.toHaveLength(0);
    expect(await errorsOf({ logoUrl: 'javascript:alert(1)' })).not.toHaveLength(0);
  });
});

describe('AppSettingsService', () => {
  let service: AppSettingsService;
  let repo: jest.Mocked<Repository<AppSettingsEntity>>;

  beforeEach(() => {
    repo = {
      findOneByOrFail: jest.fn().mockResolvedValue(makeSettings()),
      save: jest.fn((entity) => Promise.resolve(entity as AppSettingsEntity))
    } as unknown as jest.Mocked<Repository<AppSettingsEntity>>;
    service = new AppSettingsService(repo);
  });

  it('get đọc dòng duy nhất id=1', async () => {
    expect(await service.get()).toMatchObject({ appName: 'Quản lý chi tiêu nhóm', primaryColor: '#4CAF50' });
    expect(repo.findOneByOrFail).toHaveBeenCalledWith({ id: 1 });
  });

  it('update chỉ đổi trường được gửi và đặt lại updatedAt', async () => {
    const result = await service.update({ primaryColor: '#42A5F5' });

    expect(result).toMatchObject({ appName: 'Quản lý chi tiêu nhóm', logoUrl: null, primaryColor: '#42A5F5' });
    expect(result.updatedAt.getTime()).toBeGreaterThan(new Date('2026-11-01T00:00:00Z').getTime());
  });

  it('update với logoUrl null thì gỡ logo', async () => {
    repo.findOneByOrFail.mockResolvedValue(makeSettings({ logoUrl: 'https://x/logo.png' }));

    expect((await service.update({ logoUrl: null })).logoUrl).toBeNull();
  });
});
