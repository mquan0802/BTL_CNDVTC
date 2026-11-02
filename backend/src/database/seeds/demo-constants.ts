/** Dùng chung giữa `demo.seed.ts` và `demo-webhook.ts` — tách riêng vì import `demo.seed.ts` là chạy seed. */

/** Mật khẩu chung của mọi tài khoản demo — ghi trong docs/demo/README.md. */
export const DEMO_PASSWORD = 'Demo@2026';

/** Thiết bị lắng nghe giả lập của kịch bản 4 — `npm run demo:webhook` tìm theo đúng nhãn này. */
export const DEMO_DEVICE_LABEL = 'Máy demo kịch bản 4';

/** Nhóm của kịch bản 4 — `npm run demo:webhook` tìm theo đúng tên này. */
export const DEMO_WEBHOOK_GROUP = 'Phòng vệ webhook';

/** Gói ngân hàng giả lập: chỉ `npm run demo:webhook` gửi thông báo của gói này. */
export const DEMO_BANK_PACKAGE = 'vn.demo.bank';
