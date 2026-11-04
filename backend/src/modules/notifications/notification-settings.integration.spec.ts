import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { CHANNEL_ADAPTERS } from './channels/channel-adapter.interface';
import { NOTIFICATION_TYPE_KEYS } from './constants/notification-type.constant';
import { NotificationChannelsService } from './notification-channels.service';
import { NotificationSettingsService } from './notification-settings.service';

describe('NotificationSettingsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let settings: NotificationSettingsService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [NotificationSettingsService, NotificationChannelsService, { provide: CHANNEL_ADAPTERS, useValue: [] }]
    });
    ds = moduleRef.get(DataSource);
    settings = moduleRef.get(NotificationSettingsService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const itemOf = async (userId: string, channelKey: string, type: string) =>
    (await settings.getSettings(userId)).items.find((i) => i.channelKey === channelKey && i.type === type);

  describe('getSettings', () => {
    it('người dùng mới: mọi (kênh, loại) đều bật — không có dòng nào trong DB', async () => {
      const userId = await seedUser(ds);

      const result = await settings.getSettings(userId);

      expect(result.channels).toEqual([{ key: 'PUSH', label: 'Thông báo đẩy' }]);
      expect(result.items).toHaveLength(NOTIFICATION_TYPE_KEYS.length); // 1 kênh × 11 loại
      expect(result.items.every((i) => i.enabled)).toBe(true);
    });

    it('DEBT_REMINDER luôn enabled + mandatory để màn hình hiện công tắc bật và khoá', async () => {
      const userId = await seedUser(ds);

      expect(await itemOf(userId, 'PUSH', 'DEBT_REMINDER')).toEqual({
        channelKey: 'PUSH',
        type: 'DEBT_REMINDER',
        enabled: true,
        mandatory: true
      });
      expect(await itemOf(userId, 'PUSH', 'EXPENSE_CREATED')).toMatchObject({ mandatory: false });
    });

    it('kênh bị admin tắt thì không hiện trong cài đặt của người dùng', async () => {
      const userId = await seedUser(ds);
      await ds.query(`UPDATE notification_channels SET enabled = false WHERE key = 'PUSH'`);
      try {
        expect((await settings.getSettings(userId)).channels).toEqual([]);
      } finally {
        await ds.query(`UPDATE notification_channels SET enabled = true WHERE key = 'PUSH'`);
      }
    });
  });

  describe('updateSettings', () => {
    it('tắt một loại → getSettings phản ánh; bật lại → trở về mặc định', async () => {
      const userId = await seedUser(ds);

      await settings.updateSettings(userId, {
        items: [{ channelKey: 'PUSH', type: 'EXPENSE_CREATED', enabled: false }]
      });
      expect(await itemOf(userId, 'PUSH', 'EXPENSE_CREATED')).toMatchObject({ enabled: false });

      await settings.updateSettings(userId, {
        items: [{ channelKey: 'PUSH', type: 'EXPENSE_CREATED', enabled: true }]
      });
      expect(await itemOf(userId, 'PUSH', 'EXPENSE_CREATED')).toMatchObject({ enabled: true });
    });

    it('QĐ-8: tắt loại bắt buộc → 400 NOTIFICATION_TYPE_MANDATORY và KHÔNG ghi gì', async () => {
      const userId = await seedUser(ds);

      await expect(
        settings.updateSettings(userId, {
          items: [
            { channelKey: 'PUSH', type: 'EXPENSE_CREATED', enabled: false },
            { channelKey: 'PUSH', type: 'DEBT_REMINDER', enabled: false }
          ]
        })
      ).rejects.toMatchObject({ errorCode: 'NOTIFICATION_TYPE_MANDATORY' });

      // kiểm trước khi ghi: dòng hợp lệ đi cùng cũng không được lọt vào
      expect(await itemOf(userId, 'PUSH', 'EXPENSE_CREATED')).toMatchObject({ enabled: true });
    });

    it('kênh không tồn tại hoặc đang tắt → 400 NOTIFICATION_CHANNEL_NOT_FOUND', async () => {
      const userId = await seedUser(ds);

      await expect(
        settings.updateSettings(userId, { items: [{ channelKey: 'SMS', type: 'EXPENSE_CREATED', enabled: false }] })
      ).rejects.toMatchObject({ errorCode: 'NOTIFICATION_CHANNEL_NOT_FOUND' });
    });

    it('cùng một cặp (kênh, loại) xuất hiện hai lần → bản cuối thắng, không vỡ ON CONFLICT', async () => {
      const userId = await seedUser(ds);

      await settings.updateSettings(userId, {
        items: [
          { channelKey: 'PUSH', type: 'FRIEND_REQUEST', enabled: false },
          { channelKey: 'PUSH', type: 'FRIEND_REQUEST', enabled: true }
        ]
      });

      expect(await itemOf(userId, 'PUSH', 'FRIEND_REQUEST')).toMatchObject({ enabled: true });
    });

    it('ghi nhiều dòng trong một lần cập nhật', async () => {
      const userId = await seedUser(ds);

      await settings.updateSettings(userId, {
        items: (['FRIEND_REQUEST', 'GROUP_MEMBER_ADDED', 'EXPENSE_CREATED'] as const).map((type) => ({
          channelKey: 'PUSH',
          type,
          enabled: false
        }))
      });

      const [{ n }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM notification_preferences WHERE user_id = $1`,
        [userId]
      );
      expect(n).toBe('3');
    });
  });

  describe('device token', () => {
    const tokensOf = (userId: string) =>
      ds.query<{ token: string; platform: string }[]>(`SELECT token, platform FROM device_tokens WHERE user_id = $1`, [
        userId
      ]);

    it('đăng ký token mới', async () => {
      const userId = await seedUser(ds);
      const token = `tok-${userId}-aaaaaaaaaa`;

      await settings.registerToken(userId, { token, platform: 'android' });

      expect(await tokensOf(userId)).toEqual([{ token, platform: 'android' }]);
    });

    it('đăng ký lại cùng token từ tài khoản khác → quyền sở hữu chuyển cho người đăng nhập gần nhất', async () => {
      const [a, b] = [await seedUser(ds), await seedUser(ds)];
      const token = `shared-${a}-aaaaaaaaaa`;

      await settings.registerToken(a, { token, platform: 'android' });
      await settings.registerToken(b, { token, platform: 'android' });

      expect(await tokensOf(a)).toHaveLength(0);
      expect(await tokensOf(b)).toHaveLength(1);
    });

    it('đăng ký lại cùng token của chính mình không sinh dòng thứ hai', async () => {
      const userId = await seedUser(ds);
      const token = `again-${userId}-aaaaaaaaaa`;

      await settings.registerToken(userId, { token, platform: 'android' });
      await settings.registerToken(userId, { token, platform: 'android' });

      expect(await tokensOf(userId)).toHaveLength(1);
    });

    it('huỷ đăng ký xoá token của mình', async () => {
      const userId = await seedUser(ds);
      const token = `del-${userId}-aaaaaaaaaa`;
      await settings.registerToken(userId, { token, platform: 'ios' });

      await settings.unregisterToken(userId, token);

      expect(await tokensOf(userId)).toHaveLength(0);
    });

    it('KHÔNG xoá được token đang thuộc người khác', async () => {
      const [owner, other] = [await seedUser(ds), await seedUser(ds)];
      const token = `own-${owner}-aaaaaaaaaa`;
      await settings.registerToken(owner, { token, platform: 'android' });

      await settings.unregisterToken(other, token);

      expect(await tokensOf(owner)).toHaveLength(1);
    });
  });
});
