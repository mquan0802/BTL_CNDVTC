/**
 * Đối chiếu `VIETQR_BANKS` với API công khai https://api.vietqr.io/v2/banks.
 *
 *   node scripts/check-vietqr-banks.mjs          # chỉ báo cáo khác biệt
 *   node scripts/check-vietqr-banks.mjs --write  # ghi đè file hằng số theo API
 *
 * Danh sách ngân hàng gần như bất biến nên ta giữ nó là hằng số trong mã nguồn
 * (không gọi API lúc chạy — sinh QR là đường tiền, không nên phụ thuộc dịch vụ
 * bên thứ ba). Lệnh này để thỉnh thoảng kiểm lại, và để cập nhật có review.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const CONSTANT_PATH = join(dirname(fileURLToPath(import.meta.url)), '../src/modules/users/constants/vietqr-banks.constant.ts');
const API = 'https://api.vietqr.io/v2/banks';

const response = await fetch(API);
if (!response.ok) {
  console.error(`Không gọi được ${API}: HTTP ${response.status}`);
  process.exit(1);
}

const remote = (await response.json()).data
  .filter((b) => b.transferSupported === 1)
  .map((b) => ({ code: b.code, bin: b.bin, name: b.shortName }))
  .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));

const source = readFileSync(CONSTANT_PATH, 'utf8');
const local = [...source.matchAll(/\{ code: '([^']+)',\s*bin: '([^']+)', name: '([^']+)' \}/g)].map((m) => ({
  code: m[1],
  bin: m[2],
  name: m[3]
}));

const localByBin = new Map(local.map((b) => [b.bin, b]));
const remoteByBin = new Map(remote.map((b) => [b.bin, b]));

const added = remote.filter((b) => !localByBin.has(b.bin));
const removed = local.filter((b) => !remoteByBin.has(b.bin));
const changed = remote.filter((b) => {
  const l = localByBin.get(b.bin);
  return l && (l.code !== b.code || l.name !== b.name);
});

console.log(`API: ${remote.length} ngân hàng hỗ trợ chuyển khoản · file: ${local.length} dòng`);
for (const b of added) console.log(`  + THÊM   ${b.code} ${b.bin} ${b.name}`);
for (const b of removed) console.log(`  - BỎ     ${b.code} ${b.bin} ${b.name}`);
for (const b of changed) {
  const l = localByBin.get(b.bin);
  console.log(`  ~ ĐỔI    ${b.bin}: ${l.code}/${l.name} → ${b.code}/${b.name}`);
}

const drift = added.length + removed.length + changed.length;
if (drift === 0) {
  console.log('Khớp hoàn toàn, không cần sửa gì.');
  process.exit(0);
}

if (!process.argv.includes('--write')) {
  console.log(`\n${drift} khác biệt. Chạy lại với --write để cập nhật file hằng số.`);
  process.exit(1);
}

const width = Math.max(...remote.map((b) => b.code.length));
const rows = remote
  .map((b) => `  { code: ${`'${b.code}',`.padEnd(width + 3)} bin: '${b.bin}', name: '${b.name.replace(/'/g, "\\'")}' }`)
  .join(',\n');

writeFileSync(
  CONSTANT_PATH,
  source.replace(/export const VIETQR_BANKS: readonly VietQrBank\[\] = \[[\s\S]*?\] as const;/, `export const VIETQR_BANKS: readonly VietQrBank[] = [\n${rows}\n] as const;`),
  'utf8'
);
console.log(`\nĐã ghi ${remote.length} ngân hàng vào ${CONSTANT_PATH}`);
