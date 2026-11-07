import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { AppSettingsService } from './app-settings.service';

describe('Cài đặt ứng dụng (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: AppSettingsService;
  let original: Awaited<ReturnType<AppSettingsService['get']>>;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [AppSettingsService] });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(AppSettingsService);
    original = await service.get();
  });

  afterAll(async () => {
    // DB test là DB dùng chung — trả lại cài đặt như cũ để không đổi giao diện của người khác.
    await service.update({ appName: original.appName, logoUrl: original.logoUrl, primaryColor: original.primaryColor });
    await moduleRef.close();
  });

  it('migration chèn sẵn đúng một dòng', async () => {
    expect(await ds.query(`SELECT count(*)::int AS n FROM app_settings`)).toEqual([{ n: 1 }]);
  });

  it('CHECK id = 1 chặn dòng thứ hai', async () => {
    await expect(ds.query(`INSERT INTO app_settings (id) VALUES (2)`)).rejects.toThrow(/app_settings_id_check/);
  });

  it('update lưu xuống DB và get đọc lại được', async () => {
    await service.update({
      appName: 'Chia Tiền Test',
      logoUrl: 'https://example.com/logo.png',
      primaryColor: '#42A5F5'
    });

    expect(await service.get()).toMatchObject({
      appName: 'Chia Tiền Test',
      logoUrl: 'https://example.com/logo.png',
      primaryColor: '#42A5F5'
    });

    await service.update({ logoUrl: null });
    expect((await service.get()).logoUrl).toBeNull();
  });
});
