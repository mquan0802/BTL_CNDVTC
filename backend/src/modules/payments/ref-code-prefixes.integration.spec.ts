import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { configureReferenceCodes, generateReferenceCode, referenceCodePattern } from './reference-code';
import { RefCodePrefixesLoader } from './ref-code-prefixes.loader';

// Tiền tố riêng của test — DB dùng chung với Render nên phải dọn ngay sau khi chạy.
const TEST_PREFIX = 'ZQXW';

describe('RefCodePrefixesLoader — tiền tố mã tham chiếu (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let loader: RefCodePrefixesLoader;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [RefCodePrefixesLoader] });
    ds = moduleRef.get(DataSource);
    loader = moduleRef.get(RefCodePrefixesLoader);
  });

  afterAll(async () => {
    await ds.query(`DELETE FROM ref_code_prefixes WHERE prefix = $1`, [TEST_PREFIX]);
    configureReferenceCodes('BTL', ['BTL']);
    await moduleRef.close();
  });

  it('migration đã gom tiền tố cũ BTL từ payment_intents', async () => {
    const rows = await ds.query<{ prefix: string }[]>(`SELECT prefix FROM ref_code_prefixes`);

    expect(rows.map((r) => r.prefix)).toContain('BTL');
  });

  it('đổi REF_CODE_PREFIX: sinh mã theo tiền tố mới, vẫn nhận mã BTL cũ, tiền tố mới được ghi lại', async () => {
    await loader.load(TEST_PREFIX);

    expect(generateReferenceCode().startsWith(TEST_PREFIX)).toBe(true);
    expect('ND: BTL7K3M4X'.match(referenceCodePattern())?.[0]).toBe('BTL7K3M4X');
    const [row] = await ds.query<{ n: number }[]>(
      `SELECT count(*)::int AS n FROM ref_code_prefixes WHERE prefix = $1`,
      [TEST_PREFIX]
    );
    expect(row.n).toBe(1);
  });

  it('khởi động lại với cùng tiền tố không ghi trùng', async () => {
    await loader.load(TEST_PREFIX);
    await loader.load(TEST_PREFIX);

    const [row] = await ds.query<{ n: number }[]>(
      `SELECT count(*)::int AS n FROM ref_code_prefixes WHERE prefix = $1`,
      [TEST_PREFIX]
    );
    expect(row.n).toBe(1);
  });
});
