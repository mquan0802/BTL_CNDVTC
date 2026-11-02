import 'reflect-metadata';
import { config as loadEnv } from 'dotenv';
import { deriveDeviceSecret, signBankNotification } from '../../modules/payments/listener-signature';
import dataSource from '../data-source';
import { DEMO_BANK_PACKAGE, DEMO_DEVICE_LABEL, DEMO_PASSWORD, DEMO_WEBHOOK_GROUP } from './demo-constants';

loadEnv();

/**
 * `npm run demo:webhook` — kịch bản demo 4 (đặc tả Mục 13): đóng vai máy lắng nghe của Khoa, gửi
 * thông báo ngân hàng có chữ ký tới backend ĐANG CHẠY qua HTTP thật, rồi lần lượt thử ba kiểu tấn
 * công. Cần chạy `npm run seed` trước (dựng thanh toán PENDING Hà → Khoa và thiết bị giả lập).
 *
 * Mỗi bước in ra yêu cầu, phản hồi và kết quả mong đợi; sai kỳ vọng thì thoát mã 1 — dùng luôn làm
 * bài tập dượt trước buổi bảo vệ.
 */

const API = process.env.DEMO_API_URL ?? `http://localhost:${process.env.PORT ?? '3000'}/api/v1`;

let failed = 0;

interface Signed {
  raw: string;
  timestamp: string;
  signature: string;
}

async function api<T>(method: string, path: string, opts: { token?: string; body?: unknown } = {}): Promise<T> {
  const res = await fetch(API + path, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(opts.token ? { Authorization: `Bearer ${opts.token}` } : {})
    },
    body: opts.body === undefined ? undefined : JSON.stringify(opts.body)
  });
  const json = (await res.json()) as { data?: T; message?: string };
  if (!res.ok) throw new Error(`${method} ${path} → ${res.status}: ${json.message ?? JSON.stringify(json)}`);
  return json.data;
}

async function login(email: string): Promise<string> {
  return (await api<{ accessToken: string }>('POST', '/auth/demo', { body: { email, password: DEMO_PASSWORD } }))
    .accessToken;
}

/** Gửi y như NotificationListenerService bên Kotlin: thân thô + 3 header. */
async function send(deviceId: string, req: Signed): Promise<{ status: number; body: string }> {
  const res = await fetch(`${API}/payments/bank-notifications`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Device-Id': deviceId,
      'X-Timestamp': req.timestamp,
      'X-Signature': req.signature
    },
    body: req.raw
  });
  return { status: res.status, body: await res.text() };
}

function step(title: string): void {
  console.log(`\n━━ ${title}`);
}

function expect(label: string, ok: boolean, actual: string): void {
  if (!ok) failed++;
  console.log(`   ${ok ? '✔' : '✘'} ${label}  (thực tế: ${actual})`);
}

function formatVnd(amount: string): string {
  return Number(amount).toLocaleString('en-US');
}

async function main(): Promise<void> {
  console.log(`Backend: ${API}`);
  const masterKey = process.env.LISTENER_MASTER_KEY;
  if (!masterKey) throw new Error('Thiếu LISTENER_MASTER_KEY — phải trùng với giá trị backend đang dùng');

  // ─── Chuẩn bị: thiết bị của Khoa, thanh toán PENDING của Hà ─────────────────
  const khoa = await login('khoa@demo.test');
  const ha = await login('ha@demo.test');

  const devices = await api<{ id: string; label: string }[]>('GET', '/listener-devices', { token: khoa });
  const device = devices.find((d) => d.label === DEMO_DEVICE_LABEL);
  if (!device) throw new Error(`Không thấy thiết bị "${DEMO_DEVICE_LABEL}" — chạy npm run seed trước`);
  const secret = deriveDeviceSecret(masterKey, device.id);

  const groups = await api<{ id: string; name: string; myBalance: string }[]>('GET', '/groups', { token: ha });
  const group = groups.find((g) => g.name === DEMO_WEBHOOK_GROUP);
  if (!group) throw new Error(`Không thấy nhóm "${DEMO_WEBHOOK_GROUP}" — chạy npm run seed trước`);
  const pending = await api<{ id: string; amount: string }[]>('GET', `/groups/${group.id}/settlements?status=PENDING`, {
    token: ha
  });
  if (pending.length === 0) {
    throw new Error('Thanh toán của kịch bản 4 đã xong từ lần chạy trước — chạy npm run seed để dựng lại');
  }
  const settlement = pending[0];
  const intent = await api<{ refCode: string }>('POST', `/settlements/${settlement.id}/payment-intent`, {
    token: ha
  });
  const balanceOfHa = async () =>
    (await api<{ id: string; myBalance: string }[]>('GET', '/groups', { token: ha })).find((g) => g.id === group.id)
      .myBalance;

  console.log(`Nhóm: ${group.name} · Hà nợ Khoa ${formatVnd(settlement.amount)}đ · mã tham chiếu ${intent.refCode}`);
  console.log(`Số dư của Hà lúc đầu: ${await balanceOfHa()}`);

  // Ký lùi 60 giây: vẫn trong ngưỡng 5 phút, và bảo đảm bước 4 đổi được sang một mốc giờ KHÁC.
  const timestamp = String(Math.floor(Date.now() / 1000) - 60);
  const raw = JSON.stringify({
    pkg: DEMO_BANK_PACKAGE,
    rawText: `TK 0000000000|GD: +${formatVnd(settlement.amount)}VND|SD: 5,230,000VND|ND: ${intent.refCode} DO THU HA chuyen tien`,
    postedAt: Date.now() - 60_000
  });
  const valid: Signed = { raw, timestamp, signature: signBankNotification(secret, timestamp, raw) };

  // ─── Bước 1 ─────────────────────────────────────────────────────────────────
  step('Bước 1 · Gửi một thông báo ngân hàng hợp lệ');
  const r1 = await send(device.id, valid);
  expect('200 và outcome COMPLETED', r1.status === 200 && r1.body.includes('COMPLETED'), `${r1.status} ${r1.body}`);
  const afterValid = await balanceOfHa();
  expect('Số dư của Hà về 0', afterValid === '0', afterValid);

  // ─── Bước 2 ─────────────────────────────────────────────────────────────────
  step('Bước 2 · Sửa MỘT byte trong thân (2,000 → 9,000), giữ nguyên chữ ký');
  const tampered: Signed = { ...valid, raw: valid.raw.replace(`+${formatVnd(settlement.amount)}VND`, '+9,000VND') };
  const r2 = await send(device.id, tampered);
  expect('Bị từ chối 401 BAD_SIGNATURE', r2.status === 401 && r2.body.includes('BAD_SIGNATURE'), `${r2.status}`);
  await dataSource.initialize();
  const [evidence] = await dataSource.query<{ failure_reason: string; raw_text: string }[]>(
    `SELECT failure_reason, raw_payload ->> 'rawText' AS raw_text FROM webhook_events
     WHERE raw_payload ->> 'deviceId' = $1 ORDER BY received_at DESC LIMIT 1`,
    [device.id]
  );
  expect(
    'Yêu cầu giả mạo VẪN được ghi lại làm bằng chứng trong webhook_events',
    evidence?.failure_reason === 'BAD_SIGNATURE' && evidence.raw_text.includes('+9,000VND'),
    evidence ? `${evidence.failure_reason} · "${evidence.raw_text}"` : 'không có dòng nào'
  );

  // ─── Bước 3 ─────────────────────────────────────────────────────────────────
  step('Bước 3 · Gửi lại y nguyên yêu cầu hợp lệ ở bước 1 (replay)');
  const r3 = await send(device.id, valid);
  expect('200 nhưng outcome DUPLICATE', r3.status === 200 && r3.body.includes('DUPLICATE'), `${r3.status} ${r3.body}`);
  const afterReplay = await balanceOfHa();
  expect('Số dư KHÔNG đổi', afterReplay === afterValid, afterReplay);
  const [{ count }] = await dataSource.query<{ count: string }[]>(
    `SELECT COUNT(*) AS count FROM settlements WHERE group_id = $1 AND status = 'COMPLETED'`,
    [group.id]
  );
  expect('Chỉ có đúng một thanh toán hoàn tất', count === '1', count);

  // ─── Bước 4 ─────────────────────────────────────────────────────────────────
  step('Bước 4 · Lấy yêu cầu cũ, đổi X-Timestamp thành giờ hiện tại');
  const restamped: Signed = { ...valid, timestamp: String(Math.floor(Date.now() / 1000)) };
  const r4 = await send(device.id, restamped);
  expect(
    'Bị từ chối 401 ngay ở lớp chữ ký (chữ ký ký cả X-Timestamp)',
    r4.status === 401 && r4.body.includes('BAD_SIGNATURE'),
    `${r4.status}`
  );

  await dataSource.destroy();
  console.log(failed === 0 ? '\nTất cả các bước đúng như mong đợi.' : `\n${failed} bước KHÔNG đúng mong đợi.`);
  if (failed > 0) process.exitCode = 1;
}

main().catch(async (error: unknown) => {
  console.error(`\n✘ ${(error as Error).message}`);
  if (dataSource.isInitialized) await dataSource.destroy();
  process.exit(1);
});
