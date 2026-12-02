import { randomUUID } from 'node:crypto';
import { INestApplication, Logger, ValidationPipe } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import request from 'supertest';
import { DataSource } from 'typeorm';
import { BalancesService } from 'src/modules/balances/balances.service';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { seedBankRule, seedPendingPayment, signedRequest } from 'src/test-support/bank-listener-fixtures';
import { creditText, debitText } from 'src/test-support/bank-samples';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { BankNotificationsController } from './bank-notifications.controller';
import { BankNotificationsService } from './bank-notifications.service';
import { bankEventFingerprint, signBankNotification } from './listener-signature';
import { ListenerDevicesService } from './listener-devices.service';
import { ReconciliationService } from './reconciliation.service';
import { generateReferenceCode } from './reference-code';

describe('POST /payments/bank-notifications — bốn lớp phòng vệ (Postgres thật, HTTP thật)', () => {
  let moduleRef: TestingModule;
  let app: INestApplication;
  let ds: DataSource;
  let devices: ListenerDevicesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [ReconciliationService, ListenerDevicesService, BankNotificationsService],
      controllers: [BankNotificationsController]
    });
    // Giống main.ts: thiếu rawBody thì không còn bytes gốc để kiểm chữ ký.
    app = moduleRef.createNestApplication({ rawBody: true });
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
    await app.init();
    ds = moduleRef.get(DataSource);
    devices = moduleRef.get(ListenerDevicesService);
  });

  afterAll(async () => {
    await app.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const post = (raw: string, headers: Record<string, string>) =>
    request(app.getHttpServer())
      .post('/payments/bank-notifications')
      .set('Content-Type', 'application/json')
      .set(headers)
      .send(raw);

  const bodyOf = (res: request.Response) => res.body as { outcome?: string; errorCode?: string };
  const settlementOf = (id: string) => ds.getRepository(SettlementEntity).findOneByOrFail({ id });
  const countEvents = async (where: string, params: unknown[]) => {
    const [{ count }] = await ds.query<{ count: string }[]>(
      `SELECT COUNT(*) AS count FROM webhook_events WHERE ${where}`,
      params
    );
    return Number(count);
  };

  /** Một thanh toán chờ, một quy tắc riêng, hai máy: A là người nhận, B là người trả. */
  async function setup() {
    const p = await seedPendingPayment(moduleRef);
    const rule = await seedBankRule(ds);
    return {
      ...p,
      pkg: rule.packageName,
      deviceA: await devices.register(p.a.userId, 'Máy A'),
      deviceB: await devices.register(p.b.userId, 'Máy B')
    };
  }

  it('hợp lệ → 200 COMPLETED: settlement hoàn tất với số thực nhận, khoản chi bị khoá, máy được ghi last_used_at', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

    const res = await post(raw, headers);

    expect([res.status, bodyOf(res).outcome]).toEqual([200, 'COMPLETED']);
    expect(await settlementOf(ctx.settlementId)).toMatchObject({
      status: 'COMPLETED',
      amount: '30000',
      actualAmount: '30000'
    });
    const [{ status }] = await ds.query<{ status: string }[]>(`SELECT status FROM expenses WHERE group_id = $1`, [
      ctx.groupId
    ]);
    expect(status).toBe('LOCKED');
    const [{ lastUsedAt }] = await ds.query<{ lastUsedAt: Date | null }[]>(
      `SELECT last_used_at AS "lastUsedAt" FROM listener_devices WHERE id = $1`,
      [ctx.deviceA.deviceId]
    );
    expect(lastUsedAt).toBeInstanceOf(Date);
  });

  describe('userIds — máy ghi nhật ký đúng tài khoản (Mục 12.2)', () => {
    const sorted = (ids: unknown) => [...(ids as string[])].sort();

    it('200: chỉ kèm bên của thanh toán ĐANG GẮN vào máy gửi — không lộ tài khoản bên kia', async () => {
      const ctx = await setup();
      const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

      const res = await post(raw, headers);

      expect(res.status).toBe(200);
      expect(sorted((res.body as { userIds: unknown }).userIds)).toEqual([ctx.a.userId]);
    });

    it('200: máy gắn cả hai bên thì kèm cả hai', async () => {
      const ctx = await setup();
      await ds.query(`INSERT INTO listener_device_users (device_id, user_id) VALUES ($1, $2)`, [
        ctx.deviceA.deviceId,
        ctx.b.userId
      ]);
      const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

      const res = await post(raw, headers);

      expect(res.status).toBe(200);
      expect(sorted((res.body as { userIds: unknown }).userIds)).toEqual(sorted([ctx.a.userId, ctx.b.userId]));
    });

    it('409 NOT_OWNER: chỉ kèm tài khoản của chính máy gửi, ở details.userIds', async () => {
      const ctx = await setup();
      // Máy người TRẢ báo tiền VÀO → bên kỳ vọng (người nhận) không có trên máy.
      const { raw, headers } = signedRequest(ctx.deviceB, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

      const res = await post(raw, headers);

      expect([res.status, bodyOf(res).errorCode]).toEqual([409, 'NOT_OWNER']);
      const body = res.body as { details: { userIds: unknown } };
      expect(sorted(body.details.userIds)).toEqual([ctx.b.userId]);
    });

    it('404 mã không tồn tại: userIds rỗng', async () => {
      const ctx = await setup();
      const ghost = generateReferenceCode();
      const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ghost, '30,000') });

      const res = await post(raw, headers);

      expect([res.status, bodyOf(res).errorCode]).toEqual([404, 'UNKNOWN_REF_CODE']);
      expect((res.body as { details: { userIds: unknown } }).details.userIds).toEqual([]);
    });
  });

  it('sửa một byte thân yêu cầu, giữ nguyên chữ ký → 401 BAD_SIGNATURE, KHÔNG ghi dòng (endpoint công khai), log không lộ chữ ký (demo bước 2)', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });
    const warn = jest.spyOn(Logger.prototype, 'warn');

    const res = await post(raw.replace('30,000', '90,000'), headers);

    expect([res.status, bodyOf(res).errorCode]).toEqual([401, 'BAD_SIGNATURE']);
    expect((await settlementOf(ctx.settlementId)).status).toBe('PENDING');
    expect(
      await countEvents(`ref_code = $1 AND failure_reason = 'BAD_SIGNATURE' AND idempotency_key IS NULL`, [ctx.refCode])
    ).toBe(0);
    expect(warn).toHaveBeenCalled();
    const logged = JSON.stringify(warn.mock.calls);
    expect(logged).not.toContain(headers['X-Signature']);
    expect(logged).not.toContain('90,000');
  });

  it('gửi lại đúng yêu cầu hợp lệ → 200 DUPLICATE, chỉ một dòng, số dư không đổi (demo bước 3)', async () => {
    const ctx = await setup();
    const rawText = creditText(ctx.refCode, '30,000');
    const postedAt = Date.now();
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText, postedAt });

    expect(bodyOf(await post(raw, headers)).outcome).toBe('COMPLETED');
    const again = await post(raw, headers);

    expect([again.status, bodyOf(again).outcome]).toEqual([200, 'DUPLICATE']);
    expect(await countEvents('idempotency_key = $1', [bankEventFingerprint(ctx.pkg, rawText, postedAt)])).toBe(1);
    const balances = await moduleRef.get(BalancesService).getBalances(ctx.groupId);
    expect(balances[ctx.b.memberId]).toBe('0');
  });

  it('lấy yêu cầu cũ, sửa X-Timestamp thành giờ hiện tại, giữ chữ ký cũ → 401 BAD_SIGNATURE (demo bước 4)', async () => {
    const ctx = await setup();
    const tenMinutesAgo = String(Math.floor(Date.now() / 1000) - 600);
    const { raw, headers } = signedRequest(
      ctx.deviceA,
      { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') },
      tenMinutesAgo
    );

    const res = await post(raw, { ...headers, 'X-Timestamp': String(Math.floor(Date.now() / 1000)) });

    expect([res.status, bodyOf(res).errorCode]).toEqual([401, 'BAD_SIGNATURE']);
  });

  it('ký đúng nhưng với giờ 10 phút trước → 401 STALE_TIMESTAMP (giờ máy sai, không phải lỗi khoá)', async () => {
    const ctx = await setup();
    const tenMinutesAgo = String(Math.floor(Date.now() / 1000) - 600);
    const { raw, headers } = signedRequest(
      ctx.deviceA,
      { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') },
      tenMinutesAgo
    );

    const res = await post(raw, headers);

    expect([res.status, bodyOf(res).errorCode]).toEqual([401, 'STALE_TIMESTAMP']);
    expect((await settlementOf(ctx.settlementId)).status).toBe('PENDING');
    expect(await countEvents(`ref_code = $1 AND failure_reason = 'STALE_TIMESTAMP'`, [ctx.refCode])).toBe(1);
  });

  it('sự kiện xếp hàng 3 tiếng rồi mới gửi, ký lại với giờ mới → qua; postedAt cũ không bị so ngưỡng 5 phút', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceA, {
      pkg: ctx.pkg,
      rawText: creditText(ctx.refCode, '30,000'),
      postedAt: Date.now() - 3 * 3600 * 1000
    });

    expect(bodyOf(await post(raw, headers)).outcome).toBe('COMPLETED');
  });

  it('thiết bị đã thu hồi → 401 DEVICE_REVOKED (demo bước 7)', async () => {
    const ctx = await setup();
    await devices.revoke(ctx.a.userId, ctx.deviceA.deviceId);
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

    const revoked = await post(raw, headers);

    expect([revoked.status, bodyOf(revoked).errorCode]).toEqual([401, 'DEVICE_REVOKED']);
    expect((await settlementOf(ctx.settlementId)).status).toBe('PENDING');
  });

  it('server không biết thiết bị (UUID lạ, hoặc không phải UUID) → 401 UNKNOWN_DEVICE — máy được phép tự đăng ký mới (Mục 12.4)', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

    const unknown = await post(raw, { ...headers, 'X-Device-Id': randomUUID() });
    const garbage = await post(raw, { ...headers, 'X-Device-Id': 'khong-phai-uuid' });

    expect([unknown.status, bodyOf(unknown).errorCode]).toEqual([401, 'UNKNOWN_DEVICE']);
    expect([garbage.status, bodyOf(garbage).errorCode]).toEqual([401, 'UNKNOWN_DEVICE']);
    expect(await countEvents(`ref_code = $1`, [ctx.refCode])).toBe(0);
  });

  it('phản hồi 401 STALE_TIMESTAMP mang header Date đúng giờ server — máy dựa vào đó để tự bù giờ (Mục 12.3)', async () => {
    const ctx = await setup();
    const tenMinutesAgo = String(Math.floor(Date.now() / 1000) - 600);
    const { raw, headers } = signedRequest(
      ctx.deviceA,
      { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') },
      tenMinutesAgo
    );

    const res = await post(raw, headers);

    expect(bodyOf(res).errorCode).toBe('STALE_TIMESTAMP');
    expect(Math.abs(Date.parse(res.headers.date) - Date.now())).toBeLessThan(5000);
  });

  it('một máy gắn hai tài khoản (Mục 12.2): tiền vào cho thanh toán của tài khoản thứ hai → 200 COMPLETED', async () => {
    const ctx = await setup();
    // Máy của B (người trả) gắn thêm tài khoản A (người nhận) — ví dụ một người hai tài khoản.
    const ts = String(Math.floor(Date.now() / 1000));
    await devices.link(
      ctx.a.userId,
      ctx.deviceB.deviceId,
      ts,
      signBankNotification(ctx.deviceB.deviceSecret, ts, `link:${ctx.a.userId}`)
    );
    const { raw, headers } = signedRequest(ctx.deviceB, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

    const res = await post(raw, headers);

    expect([res.status, bodyOf(res).outcome]).toEqual([200, 'COMPLETED']);
  });

  it('đối soát lỗi giữa chừng → 500, sự kiện còn chưa xử lý; gửi lại → chạy lại trên CHÍNH dòng đó, 200 COMPLETED', async () => {
    const ctx = await setup();
    const rawText = creditText(ctx.refCode, '30,000');
    const postedAt = Date.now();
    const key = bankEventFingerprint(ctx.pkg, rawText, postedAt);
    jest.spyOn(moduleRef.get(ExpensesService), 'lockAllActiveExpenses').mockRejectedValueOnce(new Error('boom'));

    const first = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText, postedAt });
    expect((await post(first.raw, first.headers)).status).toBe(500);
    expect(await countEvents('idempotency_key = $1 AND processed_at IS NULL', [key])).toBe(1);
    expect((await settlementOf(ctx.settlementId)).status).toBe('PENDING');

    const retry = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText, postedAt });
    expect(bodyOf(await post(retry.raw, retry.headers)).outcome).toBe('COMPLETED');
    expect(await countEvents('idempotency_key = $1', [key])).toBe(1);
  });

  it('không parse được số tiền → 422 PARSE_FAILED, giữ nguyên rawText; gói không có quy tắc → 422', async () => {
    const p = await seedPendingPayment(moduleRef);
    const broken = await seedBankRule(ds, { credit: String.raw`\+([\d.,]+)\s*USD` });
    const deviceA = await devices.register(p.a.userId, 'Máy A');
    const rawText = creditText(p.refCode, '30,000');
    const postedAt = Date.now();

    const a = signedRequest(deviceA, { pkg: broken.packageName, rawText, postedAt });
    const res = await post(a.raw, a.headers);
    const b = signedRequest(deviceA, { pkg: 'vn.test.khongcoquytac', rawText });
    const noRule = await post(b.raw, b.headers);

    expect([res.status, bodyOf(res).errorCode]).toEqual([422, 'PARSE_FAILED']);
    expect([noRule.status, bodyOf(noRule).errorCode]).toEqual([422, 'PARSE_FAILED']);
    const [row] = await ds.query<{ rawText: string; failureReason: string }[]>(
      `SELECT raw_payload ->> 'rawText' AS "rawText", failure_reason AS "failureReason"
       FROM webhook_events WHERE idempotency_key = $1`,
      [bankEventFingerprint(broken.packageName, rawText, postedAt)]
    );
    expect(row).toEqual({ rawText, failureReason: 'PARSE_FAILED' });
  });

  it('mã không thuộc thanh toán nào → 404 UNKNOWN_REF_CODE', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(generateReferenceCode()) });

    const res = await post(raw, headers);

    expect([res.status, bodyOf(res).errorCode]).toEqual([404, 'UNKNOWN_REF_CODE']);
  });

  it('máy người trả báo tiền vào → 409 NOT_OWNER, settlement không đổi', async () => {
    const ctx = await setup();
    const { raw, headers } = signedRequest(ctx.deviceB, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });

    const res = await post(raw, headers);

    expect([res.status, bodyOf(res).errorCode]).toEqual([409, 'NOT_OWNER']);
    expect((await settlementOf(ctx.settlementId)).status).toBe('PENDING');
  });

  it('tiền ra từ máy người trả rồi tiền vào từ máy người nhận → PENDING → AWAITING_CONFIRMATION → COMPLETED', async () => {
    const ctx = await setup();

    const out = signedRequest(ctx.deviceB, { pkg: ctx.pkg, rawText: debitText(ctx.refCode, '30,000') });
    expect(bodyOf(await post(out.raw, out.headers)).outcome).toBe('MARKED_PAID');
    expect(await settlementOf(ctx.settlementId)).toMatchObject({ status: 'AWAITING_CONFIRMATION', actualAmount: null });

    const inc = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });
    expect(bodyOf(await post(inc.raw, inc.headers)).outcome).toBe('COMPLETED');
  });

  it('thân yêu cầu có trường lạ → 400, đúng hợp đồng ba trường', async () => {
    const ctx = await setup();
    const raw = JSON.stringify({ pkg: ctx.pkg, rawText: creditText(ctx.refCode), postedAt: Date.now(), thua: 1 });

    expect((await post(raw, {})).status).toBe(400);
  });

  it('dọn rawText: đã xử lý quá 48 giờ thì xoá; chưa xử lý thì giữ; quá 30 ngày thì xoá bất kể (QĐ-L)', async () => {
    const insertOld = async (receivedHoursAgo: number, processedHoursAgo: number | null) => {
      const [row] = await ds.query<{ id: string }[]>(
        `INSERT INTO webhook_events (idempotency_key, ref_code, raw_payload, signature, received_at, processed_at)
         VALUES (gen_random_uuid()::text, '', '{"pkg":"vn.test","rawText":"noi dung cu","postedAt":0,"deviceId":""}', '',
                 now() - make_interval(hours => $1::int),
                 CASE WHEN $2::int IS NULL THEN NULL ELSE now() - make_interval(hours => $2::int) END)
         RETURNING id`,
        [receivedHoursAgo, processedHoursAgo]
      );
      return row.id;
    };
    const rawTextOf = async (id: string) => {
      const [r] = await ds.query<{ rawText: string | null }[]>(
        `SELECT raw_payload ->> 'rawText' AS "rawText" FROM webhook_events WHERE id = $1`,
        [id]
      );
      return r.rawText;
    };
    const processedOld = await insertOld(50, 49);
    const pendingOld = await insertOld(49, null);
    const ancient = await insertOld(31 * 24, null);
    const processedRecent = await insertOld(2, 1);

    // Yêu cầu rác (lớp 0) không kích việc dọn; yêu cầu qua được lớp chữ ký thì có.
    await post('{"pkg":"vn.test","rawText":"x","postedAt":1}', { 'X-Device-Id': 'khong-phai-uuid' });
    expect(await rawTextOf(processedOld)).toBe('noi dung cu');
    const ctx = await setup();
    const valid = signedRequest(ctx.deviceA, { pkg: ctx.pkg, rawText: creditText(ctx.refCode, '30,000') });
    await post(valid.raw, valid.headers);

    expect(await rawTextOf(processedOld)).toBeNull();
    expect(await rawTextOf(pendingOld)).toBe('noi dung cu');
    expect(await rawTextOf(ancient)).toBeNull();
    expect(await rawTextOf(processedRecent)).toBe('noi dung cu');
  });
});
