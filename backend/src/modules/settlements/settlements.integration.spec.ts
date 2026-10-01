import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';

describe('Settlements — kiểm thử tích hợp (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  it('hạ tầng: kết nối được DB test và đã có bảng settlements cùng index QT-18', async () => {
    const [{ table }] = await ds.query<{ table: string }[]>(
      `SELECT to_regclass('public.settlements')::text AS "table"`
    );
    expect(table).toBe('settlements');

    const rows = await ds.query<unknown[]>(`SELECT 1 FROM pg_indexes WHERE indexname = 'UQ_settlements_pending_pair'`);
    expect(rows).toHaveLength(1);
  });
});
