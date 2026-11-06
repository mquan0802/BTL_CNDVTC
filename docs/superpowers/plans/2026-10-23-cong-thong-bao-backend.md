# Cổng thông báo (Backend) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans để thực hiện plan này từng task một, trong chính phiên làm việc hiện tại (đây là chỉ dẫn cố định của người dùng — **không** chuyển sang subagent-driven). Các bước dùng checkbox (`- [ ]`) để theo dõi.

**Goal:** Dựng cổng thông báo chạy trong tiến trình API: xếp hàng sau commit, gửi push FCM bằng vòng rút cạn có phân loại lỗi, hộp thư in-app, cấu hình bật/tắt theo người dùng, quản trị cổng và broadcast — mà lỗi của thông báo không bao giờ làm hỏng luồng nghiệp vụ.

**Architecture:** Bảng Postgres làm hàng đợi (`notification_deliveries`); nghiệp vụ gọi `notifyAfterCommit(thunk)` → dòng hộp thư + dòng delivery được ghi **sau** commit; `NotificationDispatcherService.drain()` nhận việc bằng một câu `UPDATE … RETURNING` tự commit rồi mới gọi FCM (không giữ connection qua mạng); cron 30s chỉ là lưới an toàn. Kênh gửi là adapter đăng ký trong mã, bảng `notification_channels` là danh mục bật/tắt.

**Tech Stack:** NestJS 11, TypeORM 0.3 + `typeorm-transactional` 0.5, Postgres 17, `firebase-admin` (mới), `@nestjs/schedule` (mới), Jest + ts-jest.

**Spec:** [`docs/superpowers/specs/2026-10-23-cong-thong-bao-design.md`](../specs/2026-10-23-cong-thong-bao-design.md) — đọc kèm plan này, mọi `QĐ-n` bên dưới trỏ về đó.

## Ghi chú thực hiện (2026-11-03) — những chỗ bản thực tế lệch plan

Plan được viết khi `main` còn ở commit `2266a08`; lúc thực hiện `main` đã đi thêm 6 commit (cổng lắng nghe ngân hàng). Các lệch, theo thứ tự gặp:

| Chỗ | Plan viết | Thực tế | Cách xử lý |
|---|---|---|---|
| `@nestjs/schedule` | `npm install @nestjs/schedule` | Bản mới nhất (12.x) là **ESM thuần** (`"type": "module"`): Jest và `nest build` của repo là CommonJS nên `SyntaxError: Unexpected token 'export'` | Ghim `@nestjs/schedule@^6.1.3` (CommonJS, vẫn hỗ trợ Nest 11) |
| Timestamp migration | `1757700027000`–`031000` | `main` đã dùng `1757700027000` (AddPaymentIntentRevocation) và `…040000`–`…045000` | Đặt `1757700046000`–`050000` |
| `firebase-admin` | mã `messaging/invalid-apns-credentials` | Bản 14 không có mã này; credential APNs sai phát `messaging/third-party-auth-error` | Dùng mã thật trong test; vẫn `PERMANENT` do rơi vào nhánh "có mã nhưng không nằm trong bảng" |
| `completeSettlement` | `(id, actualAmount, actorUserId)`, ghi đè `amount` | Thêm tham số `source`; `amount` **không còn bị ghi đè**, số thực nhận nằm ở `actualAmount` | Nội dung thông báo dùng `actualAmount ?? amount`; test cập nhật chữ ký |
| Đường thanh toán mới | không có | `markPaidBySystem` (ngân hàng báo tiền ra) cũng đẩy sang `AWAITING_CONFIRMATION` | Thêm thông báo cho người nhận ở đó (có test) |
| `integration-module.ts` | dựng DB Docker `TEST_DB_*` | Dùng `DATABASE_URL` (Neon) nếu `.env` có | Không đổi; test backoff nới cận trên vì đồng hồ DB ở xa lệch ~0,4 giây |
| Số test | Task 6 "17 test" | 16 test | Plan đếm nhầm |
| ESLint | không nêu | Hook husky chạy `eslint --fix` + Prettier lúc commit; `mock.calls[0][0]` là `any` | Gõ kiểu cho mock (`jest.Mock<void, [() => Promise<EnqueueInput[]>]>`) thay vì tắt rule |

**Phát hiện thêm, chưa làm:** `NoopJoinRequestNotifier` (`groups/invites`) cũng là điểm cắm `TODO(G3-3)` — báo trưởng nhóm khi có yêu cầu vào nhóm. Cần loại thông báo thứ 12 (`JOIN_REQUEST`), là quyết định ở mức spec nên để người dùng chốt.

## Phạm vi

Plan này = gói **G3-3a → G3-3d** (backend). Mobile (G3-3e) là plan riêng vì khác bộ công cụ và chỉ phụ thuộc vào hợp đồng API ở Mục 9 của spec.

**Chủ ý không làm ở plan này** (không phải sót):

| Hạng mục | Lý do |
|---|---|
| Điểm phát `DEBT_REMINDER` | Endpoint nhắc nợ **chưa tồn tại** (`grep -ri remind backend/src` ra rỗng). Loại thông báo vẫn được định nghĩa và bắt buộc; chỉ chưa có ai phát. Làm cùng endpoint nhắc nợ |
| Điểm phát `RECURRING_EXPENSE_DUE` | Chưa có module chi tiêu định kỳ (chỉ có migration `CreateRecurringRules`) |
| Lượt quét đối soát, job dọn bảng | Giới hạn đã ghi ở Mục 8 spec |
| Áp sửa đổi vào spec hệ thống (Mục 12 spec) | Làm sau khi backend + mobile xong, để mô tả khớp thực tế |

## Global Constraints

Mọi task đều ngầm chịu các ràng buộc sau (sao nguyên từ spec và quy ước repo):

- **Thông báo không bao giờ làm hỏng nghiệp vụ (QĐ-2, QĐ-14).** Mọi điểm phát đi qua `NotificationsService.notifyAfterCommit(thunk)`. **Cấm** gọi thẳng `runOnTransactionCommit` (nó ném lỗi đồng bộ ngoài `@Transactional()`). Việc dựng nội dung (tra thành viên, tên người dùng…) nằm **bên trong** thunk, không nằm ở điểm gọi.
- **Không giữ connection/transaction qua lời gọi mạng (QĐ-15).** Nhận việc bằng một câu `UPDATE … RETURNING` tự commit.
- **Ghi nhiều dòng = một câu lệnh (QĐ-16).** Cấm `repo.save(mảng)` và vòng lặp gọi DB từng dòng. Dùng `repo.insert(mảng)` hoặc raw `INSERT … SELECT`/`unnest`. Mẻ **1.000** dòng; trần cứng của Postgres là **65.535** tham số một câu lệnh.
- **Mã lỗi FCM lấy từ bảng của Firebase**, không từ trí nhớ. Có mã nhưng không nằm trong bảng → `PERMANENT`; không có mã (lỗi mạng thô) → `TRANSIENT`. `messaging/mismatched-credential` là **lỗi của mình**, không phải token chết.
- **Backoff** sau lần thử thứ n: `[30, 120, 600, 1800, 1800]` giây. `MAX_ATTEMPTS = 5`. **Hạn dùng:** `DEBT_REMINDER` 24 giờ, `SYSTEM_ANNOUNCEMENT` 7 ngày, còn lại 1 giờ.
- **Thiếu `FIREBASE_SERVICE_ACCOUNT_JSON` thì API vẫn khởi động** và kênh PUSH tự tắt (QĐ-11).
- **Hộp thư in-app không phải kênh và không tắt được (QĐ-8).** Chỉ `DEBT_REMINDER` là bắt buộc. Chỉ đánh dấu đã đọc khi người dùng chủ động bấm.
- **Phong cách:** Prettier (`singleQuote`, không trailing comma, `printWidth` 120, `;`). Chú thích và thông báo lỗi bằng **tiếng Việt có dấu đầy đủ**. Import dùng alias `src/...`. **`strictNullChecks` đang TẮT** — không dựa vào thu hẹp kiểu qua thuộc tính boolean; dùng `'x' in obj` hoặc kiểm tra tường minh.
- **Mã lỗi nghiệp vụ:** `throw new BusinessException(errorCode, message, status?)` (`src/common/exceptions/business.exception.ts`).
- **Tham số đường dẫn phải là UUID** (`UuidParamsGuard` toàn cục), trừ `token` và `publicId`.
- **An toàn dữ liệu:** **không** chạy `npm run migration:run` / `migration:revert` thủ công — chúng đọc `DB_*` của `.env`, có thể trỏ DB đã deploy. Migration chỉ lên DB test qua `npm run test:integration` (global setup ép `TEST_DB_*`).
- **Không `git commit` khi chưa được người dùng đồng ý** (chỉ dẫn cố định). Mỗi task kết thúc bằng một **checkpoint**: tóm tắt thay đổi, dừng, chờ đồng ý rồi mới chạy lệnh commit ghi sẵn. Thông điệp commit theo Conventional Commits, thêm dòng đồng tác giả theo cấu hình phiên.

**Tiền đề môi trường cho test tích hợp:** Docker đang bật, rồi `cd backend && npm run test:db:up`.

---

## File Structure

```
backend/src/modules/notifications/
├── constants/
│   ├── notification-type.constant.ts      # 11 loại: bắt buộc? hạn dùng? (QĐ-9)
│   └── notification-error-code.constant.ts
├── channels/
│   ├── channel-adapter.interface.ts       # ChannelAdapter + CHANNEL_ADAPTERS
│   ├── push.adapter.ts                    # firebase-admin, tự tắt khi thiếu credential (QĐ-11)
│   └── push.adapter.spec.ts
├── dto/
│   ├── notification.dto.ts                # hộp thư, cài đặt, device token, broadcast
│   └── notification-channel.dto.ts
├── entities/                              # 5 entity mỏng, 1-1 với 5 bảng
├── push-error.ts                          # classifyPushError, aggregateTokenResults, BACKOFF_SECONDS
├── push-error.spec.ts
├── notification-text.ts                   # formatVnd
├── notification-text.spec.ts
├── notifications.service.ts               # notifyAfterCommit, enqueue, broadcast   ← API cho module khác
├── notification-dispatcher.service.ts     # drain (nhận việc → gửi → ghi kết quả) + cron tick
├── notification-inbox.service.ts          # list / unread-count / read / read-all
├── notification-settings.service.ts       # cài đặt theo người dùng + device token
├── notification-channels.service.ts       # CRUD danh mục kênh (admin)
├── notifications.controller.ts            # /notifications
├── notification-settings.controller.ts    # /notification-settings, /device-tokens
├── admin-notifications.controller.ts      # /admin/notification-channels, /admin/notifications/broadcast
├── notifications.module.ts
└── *.integration.spec.ts / *.spec.ts

backend/src/database/migrations/            # 1757700027000 … 1757700031000 (5 file)
backend/src/test-support/
├── fake-channel-adapter.ts                 # adapter giả ghi lại mọi lần gọi
├── notification-fixtures.ts                # seed user/delivery/token bằng SQL thô
└── integration-module.ts                   # SỬA: thêm entity + NotificationsService
```

Sửa các file có sẵn: `package.json`, `src/config/env.ts`, `src/config/env.validation.ts`, `.env.example`, `src/app.module.ts`, `src/main.ts`, `src/modules/groups/groups.service.ts` + `groups.module.ts` + `groups.service.spec.ts`, `src/modules/expenses/expenses.service.ts` + `expenses.module.ts`, `src/modules/settlements/settlements.service.ts` + `settlements.module.ts` + `settlements.service.spec.ts`, `src/modules/friendships/friendships.module.ts`; xoá `noop-friend-notification-dispatcher.provider.ts`.

---

### Task 1: Phụ thuộc và biến môi trường

**Files:**
- Modify: `backend/package.json`, `backend/package-lock.json` (qua `npm install`)
- Modify: `backend/src/config/env.ts`, `backend/src/config/env.validation.ts`, `backend/.env.example`

**Interfaces:**
- Produces: `env.firebase.serviceAccountJson: string` (chuỗi rỗng khi chưa cấu hình) — Task 4 dùng.

- [ ] **Step 1: Cài hai phụ thuộc**

```bash
cd backend && npm install @nestjs/schedule firebase-admin
```

Expected: cài xong, `package.json` có `@nestjs/schedule` và `firebase-admin` trong `dependencies`.

- [ ] **Step 2: Xác nhận những thứ mã của plan này dựa vào có thật trong bản vừa cài**

```bash
cd backend
grep -rhoE "network-error|network-timeout" node_modules/firebase-admin/lib/utils/error.js | sort -u
grep -n "sendEach(" node_modules/firebase-admin/lib/messaging/messaging.d.ts
grep -n "ttl" node_modules/firebase-admin/lib/messaging/messaging-api.d.ts | head -3
```

Expected: dòng đầu in ra đủ `network-error` và `network-timeout`; dòng hai thấy chữ ký `sendEach(`; dòng ba thấy `ttl?: number` trong `AndroidConfig` (đơn vị **mili-giây**). Nếu hai mã mạng ở dòng đầu khác tên, sửa `TRANSIENT_CODES` ở Task 3 cho khớp rồi giữ nguyên phần còn lại.

- [ ] **Step 3: Thêm cấu hình vào `env.ts`**

Trong `backend/src/config/env.ts`, thêm khối sau **ngay trước** `log: {`:

```ts
  firebase: {
    /** JSON service account trên một dòng. Thiếu → kênh PUSH tự tắt, API vẫn khởi động (QĐ-11). */
    serviceAccountJson: process.env.FIREBASE_SERVICE_ACCOUNT_JSON ?? ''
  },

```

- [ ] **Step 4: Khai báo tuỳ chọn trong schema Joi**

Trong `backend/src/config/env.validation.ts`, thêm **ngay sau** dòng `LOG_LEVEL: Joi.string()...`:

```ts

  // Tuỳ chọn có chủ ý: dựng môi trường dev, chạy test hay deploy bản chỉ dùng API không nên đòi
  // tài khoản Firebase. Thiếu thì kênh PUSH tự tắt (spec cổng thông báo, QĐ-11).
  FIREBASE_SERVICE_ACCOUNT_JSON: Joi.string().allow('').optional(),
```

- [ ] **Step 5: Ghi vào `.env.example`**

Thêm vào cuối `backend/.env.example`:

```dotenv

# Thông báo đẩy (FCM). Để trống thì kênh PUSH tự tắt, API vẫn chạy bình thường.
# Dán nguyên JSON service account trên MỘT dòng.
FIREBASE_SERVICE_ACCOUNT_JSON=
```

- [ ] **Step 6: Kiểm tra biên dịch**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json`
Expected: không lỗi.

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Tóm tắt cho người dùng: đã cài 2 gói, thêm 1 biến môi trường tuỳ chọn. Chờ đồng ý rồi mới chạy:

```bash
git add backend/package.json backend/package-lock.json backend/src/config/env.ts backend/src/config/env.validation.ts backend/.env.example
git commit -m "chore(notifications): thêm @nestjs/schedule, firebase-admin và biến FIREBASE_SERVICE_ACCOUNT_JSON"
```

---

### Task 2: Migration năm bảng

**Files:**
- Create: `backend/src/database/migrations/1757700027000-CreateNotificationChannels.ts`
- Create: `backend/src/database/migrations/1757700028000-CreateDeviceTokens.ts`
- Create: `backend/src/database/migrations/1757700029000-CreateNotificationPreferences.ts`
- Create: `backend/src/database/migrations/1757700030000-CreateNotifications.ts`
- Create: `backend/src/database/migrations/1757700031000-CreateNotificationDeliveries.ts`
- Test: `backend/src/modules/notifications/notifications-schema.integration.spec.ts`

**Interfaces:**
- Produces: các bảng `notification_channels`, `device_tokens`, `notification_preferences`, `notifications`, `notification_deliveries` với đúng tên cột ở Mục 6 của spec. Seed một dòng `notification_channels(key='PUSH')`.

- [ ] **Step 1: Viết test lược đồ (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notifications-schema.integration.spec.ts`:

```ts
import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';

describe('Lược đồ thông báo — Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  async function newUser(): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO users (email, username) VALUES ($1, 'u') RETURNING id`,
      [`u-${randomUUID()}@test.local`]
    );
    return row.id;
  }

  async function newNotification(userId: string): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO notifications (user_id, type, title, body, expires_at)
       VALUES ($1, 'EXPENSE_CREATED', 't', 'b', now() + interval '1 hour') RETURNING id`,
      [userId]
    );
    return row.id;
  }

  it('seed sẵn kênh PUSH đang bật', async () => {
    const rows = await ds.query<{ key: string; enabled: boolean }[]>(
      `SELECT key, enabled FROM notification_channels WHERE key = 'PUSH'`
    );
    expect(rows).toEqual([{ key: 'PUSH', enabled: true }]);
  });

  it('delivery chỉ nhận năm trạng thái đã định nghĩa', async () => {
    const notificationId = await newNotification(await newUser());
    await expect(
      ds.query(`INSERT INTO notification_deliveries (notification_id, channel_key, status) VALUES ($1, 'PUSH', 'BOGUS')`, [
        notificationId
      ])
    ).rejects.toThrow(/CHK_notification_deliveries_status/);
  });

  it('mỗi thông báo chỉ có một delivery trên mỗi kênh', async () => {
    const notificationId = await newNotification(await newUser());
    const insert = () =>
      ds.query(`INSERT INTO notification_deliveries (notification_id, channel_key) VALUES ($1, 'PUSH')`, [notificationId]);
    await insert();
    await expect(insert()).rejects.toThrow(/UQ_notification_deliveries_notification_channel/);
  });

  it('token thiết bị là duy nhất toàn hệ thống — một máy không thể thuộc hai tài khoản cùng lúc', async () => {
    const [a, b] = [await newUser(), await newUser()];
    const token = `tok-${randomUUID()}`;
    const insert = (userId: string) =>
      ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'android')`, [userId, token]);
    await insert(a);
    await expect(insert(b)).rejects.toThrow(/UQ_device_tokens_token/);
  });

  it('xoá người dùng thì xoá theo token, hộp thư và delivery của họ', async () => {
    const userId = await newUser();
    const notificationId = await newNotification(userId);
    await ds.query(`INSERT INTO notification_deliveries (notification_id, channel_key) VALUES ($1, 'PUSH')`, [notificationId]);
    await ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'ios')`, [userId, `t-${randomUUID()}`]);

    await ds.query(`DELETE FROM users WHERE id = $1`, [userId]);

    const [{ n }] = await ds.query<{ n: string }[]>(
      `SELECT (SELECT count(*) FROM notification_deliveries WHERE notification_id = $1)
            + (SELECT count(*) FROM notifications WHERE user_id = $2)
            + (SELECT count(*) FROM device_tokens WHERE user_id = $2) AS n`,
      [notificationId, userId]
    );
    expect(n).toBe('0');
  });
});
```

- [ ] **Step 2: Chạy test, xác nhận thất bại**

```bash
cd backend && npm run test:db:up && npm run test:integration -- notifications-schema
```

Expected: FAIL — `relation "notification_channels" does not exist` (migration chưa có nên bảng chưa tồn tại).

- [ ] **Step 3: Migration 1 — danh mục kênh**

Tạo `backend/src/database/migrations/1757700027000-CreateNotificationChannels.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Danh mục cổng gửi thông báo (spec cổng thông báo, Mục 6.1). Cùng hình dạng với `share_channels`:
 * hành vi nằm trong dữ liệu, admin bật/tắt không cần phát hành lại app. Seed PUSH ngay trong
 * migration vì đây là dữ liệu danh mục, không phụ thuộc môi trường.
 */
export class CreateNotificationChannels1757700027000 implements MigrationInterface {
  name = 'CreateNotificationChannels1757700027000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_channels" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "key" varchar(30) NOT NULL,
        "label" varchar(100) NOT NULL,
        "enabled" boolean NOT NULL DEFAULT true,
        "sort_order" int NOT NULL DEFAULT 0,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notification_channels" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_notification_channels_key" UNIQUE ("key")
      )
    `);

    await queryRunner.query(`
      INSERT INTO "notification_channels" ("key", "label", "sort_order")
      VALUES ('PUSH', 'Thông báo đẩy', 1)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_channels"`);
  }
}
```

- [ ] **Step 4: Migration 2 — token thiết bị**

Tạo `backend/src/database/migrations/1757700028000-CreateDeviceTokens.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Token FCM của từng thiết bị (spec cổng thông báo, Mục 6.2). `token` UNIQUE là ràng buộc bảo
 * mật, không phải chống trùng cho gọn: một máy lần lượt đăng nhập hai tài khoản thì thông báo
 * của người cũ không được tiếp tục nổ trên máy người mới. Đăng ký token dùng upsert theo `token`.
 */
export class CreateDeviceTokens1757700028000 implements MigrationInterface {
  name = 'CreateDeviceTokens1757700028000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "device_tokens" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "token" text NOT NULL,
        "platform" varchar(10) NOT NULL,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "last_seen_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "PK_device_tokens" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_device_tokens_token" UNIQUE ("token"),
        CONSTRAINT "CHK_device_tokens_platform" CHECK ("platform" IN ('android', 'ios', 'web')),
        CONSTRAINT "FK_device_tokens_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);

    await queryRunner.query(`CREATE INDEX "IDX_device_tokens_user_id" ON "device_tokens" ("user_id")`);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "device_tokens"`);
  }
}
```

- [ ] **Step 5: Migration 3 — cài đặt theo người dùng**

Tạo `backend/src/database/migrations/1757700029000-CreateNotificationPreferences.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Cài đặt bật/tắt của người dùng theo (kênh, loại) — spec cổng thông báo, Mục 6.3.
 * KHÔNG CÓ DÒNG nghĩa là dùng mặc định của loại (bật). Người dùng mới có đúng 0 dòng, và bảng
 * chỉ lưu những chỗ họ thật sự đổi ý — nên cũng không cần job tạo dòng mặc định khi admin thêm kênh.
 */
export class CreateNotificationPreferences1757700029000 implements MigrationInterface {
  name = 'CreateNotificationPreferences1757700029000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_preferences" (
        "user_id" uuid NOT NULL,
        "channel_key" varchar(30) NOT NULL,
        "type" varchar(40) NOT NULL,
        "enabled" boolean NOT NULL,
        CONSTRAINT "PK_notification_preferences" PRIMARY KEY ("user_id", "channel_key", "type"),
        CONSTRAINT "FK_notification_preferences_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_notification_preferences_channel" FOREIGN KEY ("channel_key")
          REFERENCES "notification_channels" ("key") ON DELETE CASCADE
      )
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_preferences"`);
  }
}
```

- [ ] **Step 6: Migration 4 — thông báo (đồng thời là hộp thư)**

Tạo `backend/src/database/migrations/1757700030000-CreateNotifications.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Sự kiện thông báo, đồng thời là hộp thư in-app (spec cổng thông báo, Mục 6.4).
 *
 * `created_at` là `timestamptz(3)` CÓ CHỦ Ý: con trỏ phân trang đi qua `Date` của JavaScript
 * (chính xác tới mili-giây), trong khi `now()` mặc định của Postgres chính xác tới micro-giây.
 * Hai dòng cùng mili-giây nhưng khác micro-giây sẽ bị bỏ sót giữa hai trang nếu cột không bị làm tròn.
 */
export class CreateNotifications1757700030000 implements MigrationInterface {
  name = 'CreateNotifications1757700030000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notifications" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "user_id" uuid NOT NULL,
        "type" varchar(40) NOT NULL,
        "title" varchar(200) NOT NULL,
        "body" text NOT NULL,
        "data" jsonb NOT NULL DEFAULT '{}'::jsonb,
        "expires_at" timestamptz NOT NULL,
        "read_at" timestamptz,
        "created_at" timestamptz(3) NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notifications" PRIMARY KEY ("id"),
        CONSTRAINT "FK_notifications_user" FOREIGN KEY ("user_id")
          REFERENCES "users" ("id") ON DELETE CASCADE
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_notifications_user_created" ON "notifications" ("user_id", "created_at" DESC, "id" DESC)
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notifications"`);
  }
}
```

- [ ] **Step 7: Migration 5 — hàng đợi gửi**

Tạo `backend/src/database/migrations/1757700031000-CreateNotificationDeliveries.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Một lần gửi một thông báo qua một kênh — đồng thời là HÀNG ĐỢI (spec cổng thông báo, Mục 6.5).
 * UNIQUE (notification_id, channel_key) chặn việc xếp hàng hai lần cho cùng một cặp.
 * Index một phần chỉ phủ dòng còn việc: bảng sẽ gần như toàn dòng SENT.
 */
export class CreateNotificationDeliveries1757700031000 implements MigrationInterface {
  name = 'CreateNotificationDeliveries1757700031000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "notification_deliveries" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "notification_id" uuid NOT NULL,
        "channel_key" varchar(30) NOT NULL,
        "status" varchar(12) NOT NULL DEFAULT 'PENDING',
        "attempts" int NOT NULL DEFAULT 0,
        "next_attempt_at" timestamptz NOT NULL DEFAULT now(),
        "last_error" text,
        "sent_at" timestamptz,
        CONSTRAINT "PK_notification_deliveries" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_notification_deliveries_notification_channel" UNIQUE ("notification_id", "channel_key"),
        CONSTRAINT "CHK_notification_deliveries_status" CHECK (
          "status" IN ('PENDING', 'SENT', 'FAILED', 'EXPIRED', 'SKIPPED')
        ),
        CONSTRAINT "FK_notification_deliveries_notification" FOREIGN KEY ("notification_id")
          REFERENCES "notifications" ("id") ON DELETE CASCADE,
        CONSTRAINT "FK_notification_deliveries_channel" FOREIGN KEY ("channel_key")
          REFERENCES "notification_channels" ("key")
      )
    `);

    await queryRunner.query(`
      CREATE INDEX "IDX_notification_deliveries_pending" ON "notification_deliveries" ("next_attempt_at")
      WHERE "status" = 'PENDING'
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "notification_deliveries"`);
  }
}
```

- [ ] **Step 8: Chạy lại test, xác nhận qua**

Run: `cd backend && npm run test:integration -- notifications-schema`
Expected: PASS, 5 test. (Global setup tự chạy 5 migration mới lên DB test trước khi test bắt đầu.)

- [ ] **Step 9: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/database/migrations/175770002[7-9]000-*.ts backend/src/database/migrations/175770003[01]000-*.ts backend/src/modules/notifications/notifications-schema.integration.spec.ts
git commit -m "feat(notifications): thêm 5 migration cho cổng thông báo"
```

---

### Task 3: Logic thuần — loại thông báo, phân loại lỗi, backoff

**Files:**
- Create: `backend/src/modules/notifications/constants/notification-type.constant.ts`
- Create: `backend/src/modules/notifications/constants/notification-error-code.constant.ts`
- Create: `backend/src/modules/notifications/push-error.ts`
- Create: `backend/src/modules/notifications/notification-text.ts`
- Test: `backend/src/modules/notifications/constants/notification-type.constant.spec.ts`
- Test: `backend/src/modules/notifications/push-error.spec.ts`
- Test: `backend/src/modules/notifications/notification-text.spec.ts`

**Interfaces:**
- Produces:
  - `type NotificationType`, `NOTIFICATION_TYPES`, `NOTIFICATION_TYPE_KEYS: NotificationType[]`, `MANDATORY_TYPES: NotificationType[]`, `isMandatory(t): boolean`, `ttlMsOf(t): number`
  - `NotificationErrorCode.{TYPE_MANDATORY, CHANNEL_NOT_FOUND, CHANNEL_NO_ADAPTER, CHANNEL_KEY_EXISTS}`
  - `type PushErrorKind = 'DEAD_TOKEN' | 'PERMANENT' | 'TRANSIENT'`, `MAX_ATTEMPTS = 5`, `BACKOFF_SECONDS: readonly number[]`
  - `classifyPushError(code: string | undefined): PushErrorKind`
  - `interface TokenResult { token: string; ok: boolean; code?: string }`
  - `interface DeliveryVerdict { outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT'; error: string | null; deadTokens: string[] }`
  - `aggregateTokenResults(results: TokenResult[]): DeliveryVerdict`
  - `formatVnd(amount: string): string`

- [ ] **Step 1: Viết test cho danh mục loại thông báo**

Tạo `backend/src/modules/notifications/constants/notification-type.constant.spec.ts`:

```ts
import {
  isMandatory,
  MANDATORY_TYPES,
  NOTIFICATION_TYPE_KEYS,
  NOTIFICATION_TYPES,
  ttlMsOf
} from './notification-type.constant';

const HOUR = 3_600_000;

describe('danh mục loại thông báo', () => {
  it('có đúng 11 loại, mỗi key vừa cột varchar(40)', () => {
    expect(NOTIFICATION_TYPE_KEYS).toHaveLength(11);
    for (const key of NOTIFICATION_TYPE_KEYS) expect(key.length).toBeLessThanOrEqual(40);
  });

  it('chỉ DEBT_REMINDER là bắt buộc — cơ chế đòi nợ không thể bị người nợ tự tắt', () => {
    expect(MANDATORY_TYPES).toEqual(['DEBT_REMINDER']);
    expect(isMandatory('DEBT_REMINDER')).toBe(true);
    expect(isMandatory('SYSTEM_ANNOUNCEMENT')).toBe(false);
  });

  it('hạn dùng: nhắc nợ 24 giờ, thông báo hệ thống 7 ngày, còn lại 1 giờ', () => {
    expect(ttlMsOf('DEBT_REMINDER')).toBe(24 * HOUR);
    expect(ttlMsOf('SYSTEM_ANNOUNCEMENT')).toBe(7 * 24 * HOUR);
    const others = NOTIFICATION_TYPE_KEYS.filter((t) => t !== 'DEBT_REMINDER' && t !== 'SYSTEM_ANNOUNCEMENT');
    for (const type of others) expect(NOTIFICATION_TYPES[type].ttlMs).toBe(HOUR);
  });
});
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/notifications/constants`
Expected: FAIL — `Cannot find module './notification-type.constant'`.

- [ ] **Step 3: Cài đặt danh mục loại và mã lỗi**

Tạo `backend/src/modules/notifications/constants/notification-type.constant.ts`:

```ts
const HOUR = 3_600_000;

/**
 * Danh mục loại thông báo (spec cổng thông báo, Mục 6.6). Là hằng trong mã chứ không phải bảng
 * (QĐ-9): một loại chỉ tồn tại khi có chỗ trong mã phát ra nó, nên bảng loại sẽ chứa toàn dòng chết.
 *
 * `mandatory`: người dùng không tắt được. `ttlMs`: sau thời gian này thì không gửi push nữa (QĐ-6) —
 * dòng hộp thư vẫn còn nguyên.
 */
export const NOTIFICATION_TYPES = {
  DEBT_REMINDER: { mandatory: true, ttlMs: 24 * HOUR },
  SETTLEMENT_AWAITING_CONFIRMATION: { mandatory: false, ttlMs: HOUR },
  SETTLEMENT_CONFIRMED: { mandatory: false, ttlMs: HOUR },
  SETTLEMENT_REJECTED: { mandatory: false, ttlMs: HOUR },
  FRIEND_REQUEST: { mandatory: false, ttlMs: HOUR },
  GROUP_MEMBER_ADDED: { mandatory: false, ttlMs: HOUR },
  EXPENSE_CREATED: { mandatory: false, ttlMs: HOUR },
  EXPENSE_PAID_BY_YOU: { mandatory: false, ttlMs: HOUR },
  // Tắt được có chủ ý: một người sửa nhiều lần sinh nhiều thông báo, người nhận phải có quyền từ chối.
  EXPENSE_UPDATED: { mandatory: false, ttlMs: HOUR },
  RECURRING_EXPENSE_DUE: { mandatory: false, ttlMs: HOUR },
  SYSTEM_ANNOUNCEMENT: { mandatory: false, ttlMs: 7 * 24 * HOUR }
} as const;

export type NotificationType = keyof typeof NOTIFICATION_TYPES;

export const NOTIFICATION_TYPE_KEYS = Object.keys(NOTIFICATION_TYPES) as NotificationType[];

export const MANDATORY_TYPES: NotificationType[] = NOTIFICATION_TYPE_KEYS.filter(
  (type) => NOTIFICATION_TYPES[type].mandatory
);

export const isMandatory = (type: NotificationType): boolean => NOTIFICATION_TYPES[type].mandatory;

export const ttlMsOf = (type: NotificationType): number => NOTIFICATION_TYPES[type].ttlMs;
```

Tạo `backend/src/modules/notifications/constants/notification-error-code.constant.ts`:

```ts
export const NotificationErrorCode = {
  TYPE_MANDATORY: 'NOTIFICATION_TYPE_MANDATORY',
  CHANNEL_NOT_FOUND: 'NOTIFICATION_CHANNEL_NOT_FOUND',
  CHANNEL_NO_ADAPTER: 'NOTIFICATION_CHANNEL_NO_ADAPTER',
  CHANNEL_KEY_EXISTS: 'NOTIFICATION_CHANNEL_KEY_EXISTS'
} as const;

export type NotificationErrorCode = (typeof NotificationErrorCode)[keyof typeof NotificationErrorCode];
```

- [ ] **Step 4: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/notifications/constants`
Expected: PASS, 3 test.

- [ ] **Step 5: Viết test phân loại lỗi và backoff**

Tạo `backend/src/modules/notifications/push-error.spec.ts`:

```ts
import { aggregateTokenResults, BACKOFF_SECONDS, classifyPushError, MAX_ATTEMPTS, TokenResult } from './push-error';

describe('classifyPushError', () => {
  // Chuỗi mã lấy từ https://firebase.google.com/docs/cloud-messaging/error-codes
  it.each([
    ['messaging/registration-token-not-registered', 'DEAD_TOKEN'],
    ['messaging/invalid-registration-token', 'DEAD_TOKEN'],
    ['messaging/server-unavailable', 'TRANSIENT'],
    ['messaging/internal-error', 'TRANSIENT'],
    ['messaging/message-rate-exceeded', 'TRANSIENT'],
    ['messaging/device-message-rate-exceeded', 'TRANSIENT'],
    ['app/network-error', 'TRANSIENT'],
    ['app/network-timeout', 'TRANSIENT'],
    ['messaging/invalid-argument', 'PERMANENT'],
    ['messaging/invalid-payload', 'PERMANENT'],
    ['messaging/payload-size-limit-exceeded', 'PERMANENT'],
    ['messaging/authentication-error', 'PERMANENT'],
    ['messaging/invalid-apns-credentials', 'PERMANENT'],
    // credential của ta sai — KHÔNG phải token chết. Xoá token vì mã này là xoá sạch bảng device_tokens.
    ['messaging/mismatched-credential', 'PERMANENT'],
    // mã chưa từng thấy → PERMANENT cho nó hiện ra trong log, thay vì âm thầm thử lại 5 lần
    ['messaging/mot-ma-chua-tung-thay', 'PERMANENT']
  ])('%s → %s', (code, expected) => {
    expect(classifyPushError(code)).toBe(expected);
  });

  it('không có mã (lỗi mạng thô: ECONNRESET, timeout, DNS) → TRANSIENT', () => {
    expect(classifyPushError(undefined)).toBe('TRANSIENT');
  });
});

describe('backoff', () => {
  it('có đúng MAX_ATTEMPTS mốc, tăng dần, mốc đầu là 30 giây', () => {
    expect(BACKOFF_SECONDS).toHaveLength(MAX_ATTEMPTS);
    expect([...BACKOFF_SECONDS]).toEqual([...BACKOFF_SECONDS].sort((a, b) => a - b));
    expect(BACKOFF_SECONDS[0]).toBe(30);
  });
});

describe('aggregateTokenResults — một người nhiều máy (spec Mục 5.4)', () => {
  const ok = (token: string): TokenResult => ({ token, ok: true });
  const fail = (token: string, code?: string): TokenResult => ({ token, ok: false, code });
  const DEAD = 'messaging/registration-token-not-registered';

  it('không có token nào → PERMANENT NO_TOKEN (chưa cài app thì chờ cũng không có gì tới)', () => {
    expect(aggregateTokenResults([])).toEqual({ outcome: 'PERMANENT', error: 'NO_TOKEN', deadTokens: [] });
  });

  it('một máy nhận được là đủ → SENT, và vẫn báo token chết đi kèm để dọn', () => {
    expect(aggregateTokenResults([ok('a'), fail('b', DEAD)])).toEqual({
      outcome: 'SENT',
      error: null,
      deadTokens: ['b']
    });
  });

  it('tất cả hỏng, có ít nhất một lỗi thoáng qua → TRANSIENT', () => {
    expect(aggregateTokenResults([fail('a', DEAD), fail('b', 'messaging/server-unavailable')])).toEqual({
      outcome: 'TRANSIENT',
      error: 'messaging/server-unavailable',
      deadTokens: ['a']
    });
  });

  it('lỗi mạng thô không mang mã → TRANSIENT với error = NETWORK', () => {
    expect(aggregateTokenResults([fail('a')])).toMatchObject({ outcome: 'TRANSIENT', error: 'NETWORK' });
  });

  it('tất cả hỏng vĩnh viễn → PERMANENT kèm mã đầu tiên', () => {
    expect(aggregateTokenResults([fail('a', 'messaging/invalid-payload'), fail('b', 'messaging/invalid-argument')])).toEqual({
      outcome: 'PERMANENT',
      error: 'messaging/invalid-payload',
      deadTokens: []
    });
  });

  it('tất cả token đều chết → PERMANENT và liệt kê hết token chết để xoá', () => {
    expect(aggregateTokenResults([fail('a', DEAD), fail('b', DEAD)])).toEqual({
      outcome: 'PERMANENT',
      error: DEAD,
      deadTokens: ['a', 'b']
    });
  });
});
```

- [ ] **Step 6: Chạy, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/notifications/push-error`
Expected: FAIL — `Cannot find module './push-error'`.

- [ ] **Step 7: Cài đặt `push-error.ts`**

Tạo `backend/src/modules/notifications/push-error.ts`:

```ts
/**
 * Phân loại lỗi gửi push (spec cổng thông báo, Mục 5). Toàn hàm thuần — không chạm DB, không chạm mạng.
 * Chuỗi mã lấy từ bảng của Firebase: https://firebase.google.com/docs/cloud-messaging/error-codes
 * (bản nháp đầu của spec ghi `sender-id-mismatch` và `quota-exceeded`, cả hai đều KHÔNG tồn tại).
 */
export type PushErrorKind = 'DEAD_TOKEN' | 'PERMANENT' | 'TRANSIENT';

export const MAX_ATTEMPTS = 5;

/**
 * Giây chờ SAU lần thử thứ n (phần tử n-1). Phần tử cuối không bao giờ dùng để thử lại — hết lượt là
 * FAILED — nhưng vẫn phải có giá trị để câu SQL nhận việc không ra NULL.
 */
export const BACKOFF_SECONDS = [30, 120, 600, 1800, 1800] as const;

/** Token không bao giờ dùng lại được → xoá khỏi `device_tokens`. */
const DEAD_TOKEN_CODES = new Set(['messaging/registration-token-not-registered', 'messaging/invalid-registration-token']);

/** Lần sau có cơ hội khác đi. */
const TRANSIENT_CODES = new Set([
  'messaging/server-unavailable',
  'messaging/internal-error',
  'messaging/message-rate-exceeded',
  'messaging/device-message-rate-exceeded',
  'app/network-error',
  'app/network-timeout'
]);

export function classifyPushError(code: string | undefined): PushErrorKind {
  // Lỗi mạng thô (ECONNRESET, timeout, DNS) không mang mã FCM — đúng là loại nên thử lại.
  if (code === undefined) return 'TRANSIENT';
  if (DEAD_TOKEN_CODES.has(code)) return 'DEAD_TOKEN';
  if (TRANSIENT_CODES.has(code)) return 'TRANSIENT';
  // Có mã mà không nằm trong bảng (kể cả mismatched-credential, authentication-error…) là lỗi của mình
  // hoặc của cấu hình. Hỏng ồn ào hơn hỏng im lặng: cho nó hiện ra ngay lần đầu thay vì thử lại 5 lần.
  return 'PERMANENT';
}

export interface TokenResult {
  token: string;
  ok: boolean;
  code?: string;
}

export interface DeliveryVerdict {
  outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT';
  error: string | null;
  deadTokens: string[];
}

/** Gộp kết quả từng token của một người thành một phán quyết cho dòng delivery (spec Mục 5.4). */
export function aggregateTokenResults(results: TokenResult[]): DeliveryVerdict {
  if (results.length === 0) return { outcome: 'PERMANENT', error: 'NO_TOKEN', deadTokens: [] };

  const failed = results.filter((r) => !r.ok);
  const deadTokens = failed.filter((r) => classifyPushError(r.code) === 'DEAD_TOKEN').map((r) => r.token);

  if (failed.length < results.length) return { outcome: 'SENT', error: null, deadTokens };

  const transient = failed.find((r) => classifyPushError(r.code) === 'TRANSIENT');
  if (transient) return { outcome: 'TRANSIENT', error: transient.code ?? 'NETWORK', deadTokens };

  return { outcome: 'PERMANENT', error: failed[0].code ?? 'UNKNOWN', deadTokens };
}
```

- [ ] **Step 8: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/notifications/push-error`
Expected: PASS, 24 test.

- [ ] **Step 9: Test và cài đặt `formatVnd`**

Tạo `backend/src/modules/notifications/notification-text.spec.ts`:

```ts
import { formatVnd } from './notification-text';

describe('formatVnd', () => {
  it.each([
    ['0', '0đ'],
    ['500', '500đ'],
    ['100000', '100.000đ'],
    ['1234567', '1.234.567đ']
  ])('%s → %s', (input, expected) => {
    expect(formatVnd(input)).toBe(expected);
  });
});
```

Run: `cd backend && npx jest src/modules/notifications/notification-text` → Expected: FAIL (không có module).

Tạo `backend/src/modules/notifications/notification-text.ts`:

```ts
/**
 * "100000" → "100.000đ". Tự cài bằng regex thay vì `toLocaleString('vi-VN')` để kết quả không phụ thuộc
 * bản ICU của Node. Số tiền trong hệ thống là chuỗi `DECIMAL(20,0)` nên không có phần thập phân.
 */
export function formatVnd(amount: string): string {
  return `${amount.replace(/\B(?=(\d{3})+(?!\d))/g, '.')}đ`;
}
```

Run lại → Expected: PASS, 4 test.

- [ ] **Step 10: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/constants backend/src/modules/notifications/push-error.ts backend/src/modules/notifications/push-error.spec.ts backend/src/modules/notifications/notification-text.ts backend/src/modules/notifications/notification-text.spec.ts
git commit -m "feat(notifications): danh mục loại, phân loại lỗi push và backoff"
```

---

### Task 4: Entity, giao diện adapter và PushAdapter

**Files:**
- Create: `backend/src/modules/notifications/entities/notification-channel.entity.ts`
- Create: `backend/src/modules/notifications/entities/device-token.entity.ts`
- Create: `backend/src/modules/notifications/entities/notification-preference.entity.ts`
- Create: `backend/src/modules/notifications/entities/notification.entity.ts`
- Create: `backend/src/modules/notifications/entities/notification-delivery.entity.ts`
- Create: `backend/src/modules/notifications/channels/channel-adapter.interface.ts`
- Create: `backend/src/modules/notifications/channels/push.adapter.ts`
- Test: `backend/src/modules/notifications/channels/push.adapter.spec.ts`

**Interfaces:**
- Consumes: `aggregateTokenResults`, `TokenResult` (Task 3); `env.firebase.serviceAccountJson` (Task 1).
- Produces:
  - 5 entity: `NotificationChannelEntity`, `DeviceTokenEntity`, `NotificationPreferenceEntity`, `NotificationEntity`, `NotificationDeliveryEntity`
  - `interface ChannelSendItem { deliveryId: string; userId: string; title: string; body: string; data: Record<string, string>; ttlMs: number; targets: string[] }`
  - `interface ChannelSendResult { deliveryId: string; outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT'; error: string | null; deadTargets: string[] }`
  - `interface ChannelAdapter { readonly key: string; isReady(): boolean; send(items: ChannelSendItem[]): Promise<ChannelSendResult[]> }`
  - `const CHANNEL_ADAPTERS: unique symbol`
  - `class PushAdapter implements ChannelAdapter` (`key = 'PUSH'`)

- [ ] **Step 1: Năm entity mỏng**

Entity tồn tại cả khi code không dùng repository của nó, vì `migration:generate` so metadata entity với DB — bảng không có entity sẽ bị đề xuất `DROP`.

Tạo `backend/src/modules/notifications/entities/notification-channel.entity.ts`:

```ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

/** Bảng `notification_channels` (spec cổng thông báo, Mục 6.1). Cùng hình dạng với `share_channels`. */
@Entity('notification_channels')
export class NotificationChannelEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 30, unique: true })
  key: string;

  @Column({ type: 'varchar', length: 100 })
  label: string;

  @Column({ type: 'boolean', default: true })
  enabled: boolean;

  @Column({ name: 'sort_order', type: 'int', default: 0 })
  sortOrder: number;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
```

Tạo `backend/src/modules/notifications/entities/device-token.entity.ts`:

```ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type DevicePlatform = 'android' | 'ios' | 'web';

/** Bảng `device_tokens` (spec Mục 6.2). `token` UNIQUE toàn hệ thống: một máy chỉ thuộc một tài khoản. */
@Entity('device_tokens')
export class DeviceTokenEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'text', unique: true })
  token: string;

  @Column({ type: 'varchar', length: 10 })
  platform: DevicePlatform;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @Column({ name: 'last_seen_at', type: 'timestamptz', default: () => 'now()' })
  lastSeenAt: Date;
}
```

Tạo `backend/src/modules/notifications/entities/notification-preference.entity.ts`:

```ts
import { Column, Entity, PrimaryColumn } from 'typeorm';

/** Bảng `notification_preferences` (spec Mục 6.3). Không có dòng = dùng mặc định của loại (bật). */
@Entity('notification_preferences')
export class NotificationPreferenceEntity {
  @PrimaryColumn({ name: 'user_id', type: 'uuid' })
  userId: string;

  @PrimaryColumn({ name: 'channel_key', type: 'varchar', length: 30 })
  channelKey: string;

  @PrimaryColumn({ type: 'varchar', length: 40 })
  type: string;

  @Column({ type: 'boolean' })
  enabled: boolean;
}
```

Tạo `backend/src/modules/notifications/entities/notification.entity.ts`:

```ts
import { Column, CreateDateColumn, Entity, PrimaryColumn } from 'typeorm';

/**
 * Bảng `notifications` (spec Mục 6.4): sự kiện thông báo, đồng thời là hộp thư in-app.
 * `id` do ứng dụng sinh (không phải `@PrimaryGeneratedColumn`) để `INSERT` mảng xong là biết ngay
 * id mà không phải đọc lại — bước xếp hàng delivery cần chúng.
 */
@Entity('notifications')
export class NotificationEntity {
  @PrimaryColumn('uuid')
  id: string;

  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @Column({ type: 'varchar', length: 40 })
  type: string;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ type: 'text' })
  body: string;

  /** Tham số deep link: groupId, settlementId, expenseId… Giá trị phải là chuỗi (ràng buộc của FCM `data`). */
  @Column({ type: 'jsonb', default: () => `'{}'::jsonb` })
  data: Record<string, string>;

  @Column({ name: 'expires_at', type: 'timestamptz' })
  expiresAt: Date;

  @Column({ name: 'read_at', type: 'timestamptz', nullable: true })
  readAt: Date | null;

  /** timestamptz(3): xem ghi chú ở migration CreateNotifications — cursor đi qua Date của JS. */
  @CreateDateColumn({ name: 'created_at', type: 'timestamptz', precision: 3 })
  createdAt: Date;
}
```

Tạo `backend/src/modules/notifications/entities/notification-delivery.entity.ts`:

```ts
import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

export type DeliveryStatus = 'PENDING' | 'SENT' | 'FAILED' | 'EXPIRED' | 'SKIPPED';

/** Bảng `notification_deliveries` (spec Mục 6.5): một lần gửi qua một kênh, đồng thời là hàng đợi. */
@Entity('notification_deliveries')
export class NotificationDeliveryEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ name: 'notification_id', type: 'uuid' })
  notificationId: string;

  @Column({ name: 'channel_key', type: 'varchar', length: 30 })
  channelKey: string;

  @Column({ type: 'varchar', length: 12, default: 'PENDING' })
  status: DeliveryStatus;

  @Column({ type: 'int', default: 0 })
  attempts: number;

  @Column({ name: 'next_attempt_at', type: 'timestamptz', default: () => 'now()' })
  nextAttemptAt: Date;

  @Column({ name: 'last_error', type: 'text', nullable: true })
  lastError: string | null;

  @Column({ name: 'sent_at', type: 'timestamptz', nullable: true })
  sentAt: Date | null;
}
```

- [ ] **Step 2: Giao diện adapter**

Tạo `backend/src/modules/notifications/channels/channel-adapter.interface.ts`:

```ts
/** Một lần gửi cho một người qua một kênh. `targets` là địa chỉ của người đó trên kênh (PUSH: token FCM). */
export interface ChannelSendItem {
  deliveryId: string;
  userId: string;
  title: string;
  body: string;
  /** Tham số deep link; giá trị bắt buộc là chuỗi. */
  data: Record<string, string>;
  /** Thời gian còn lại tới `expires_at` — khai cho kênh để nó tự bỏ gói tin nếu máy offline quá lâu. */
  ttlMs: number;
  targets: string[];
}

export interface ChannelSendResult {
  deliveryId: string;
  outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT';
  error: string | null;
  /** Địa chỉ không bao giờ dùng lại được — dispatcher xoá khỏi `device_tokens`. */
  deadTargets: string[];
}

/**
 * Một cổng gửi. Adapter KHÔNG chạm DB: dispatcher nạp `targets` và ghi kết quả.
 * ponytail: dispatcher hiện nạp token FCM cho mọi kênh vì chỉ có PUSH. Khi thêm EMAIL, đưa việc tìm
 * địa chỉ vào adapter (thêm `resolveTargets`) thay vì thêm nhánh `if (channel === ...)` ở dispatcher.
 */
export interface ChannelAdapter {
  readonly key: string;
  /** false khi thiếu credential — dispatcher đánh FAILED thay vì gọi `send` (QĐ-11). */
  isReady(): boolean;
  send(items: ChannelSendItem[]): Promise<ChannelSendResult[]>;
}

export const CHANNEL_ADAPTERS = Symbol('CHANNEL_ADAPTERS');
```

- [ ] **Step 3: Viết test cho PushAdapter (sẽ thất bại)**

Tạo `backend/src/modules/notifications/channels/push.adapter.spec.ts`:

```ts
import { ChannelSendItem } from './channel-adapter.interface';
import { PushAdapter } from './push.adapter';

jest.mock('src/config/env', () => ({ env: { firebase: { serviceAccountJson: '' } } }));

const item = (deliveryId: string, targets: string[]): ChannelSendItem => ({
  deliveryId,
  userId: 'user-1',
  title: 'Tiêu đề',
  body: 'Nội dung',
  data: { groupId: 'g1' },
  ttlMs: 60_000,
  targets
});

type FakeResponse = { success: boolean; error?: { code: string } };

/** Dựng adapter rồi cắm messaging giả vào — không cần credential Firebase thật. */
function adapterWith(decide: (token: string) => FakeResponse) {
  const sendEach = jest.fn((messages: { token: string }[]) =>
    Promise.resolve({ responses: messages.map((m) => decide(m.token)) })
  );
  const adapter = new PushAdapter();
  (adapter as unknown as { messaging: unknown }).messaging = { sendEach };
  return { adapter, sendEach };
}

describe('PushAdapter', () => {
  it('thiếu credential → không sẵn sàng và KHÔNG ném lỗi lúc khởi tạo (QĐ-11)', () => {
    expect(new PushAdapter().isReady()).toBe(false);
  });

  it('một delivery không có token → PERMANENT NO_TOKEN, không gọi FCM', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));

    const [result] = await adapter.send([item('d1', [])]);

    expect(result).toEqual({ deliveryId: 'd1', outcome: 'PERMANENT', error: 'NO_TOKEN', deadTargets: [] });
    expect(sendEach).not.toHaveBeenCalled();
  });

  it('gom mọi (delivery, token) vào các lệnh sendEach tối đa 500 tin', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));
    const tokens = (prefix: string, n: number) => Array.from({ length: n }, (_, i) => `${prefix}-${i}`);

    const results = await adapter.send([item('d1', tokens('a', 700)), item('d2', tokens('b', 500))]);

    expect(sendEach.mock.calls.map(([messages]) => messages.length)).toEqual([500, 500, 200]);
    expect(results.map((r) => r.outcome)).toEqual(['SENT', 'SENT']);
  });

  it('khai ttl (mili-giây) và dữ liệu deep link vào từng tin', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));

    await adapter.send([item('d1', ['tok-1'])]);

    expect(sendEach.mock.calls[0][0][0]).toMatchObject({
      token: 'tok-1',
      notification: { title: 'Tiêu đề', body: 'Nội dung' },
      data: { groupId: 'g1' },
      android: { ttl: 60_000 }
    });
  });

  it('map kết quả từng token về đúng delivery và trả token chết để dọn', async () => {
    const { adapter } = adapterWith((token) =>
      token === 'dead'
        ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
        : { success: true }
    );

    const results = await adapter.send([item('d1', ['good', 'dead']), item('d2', ['dead2'])]);

    expect(results[0]).toEqual({ deliveryId: 'd1', outcome: 'SENT', error: null, deadTargets: ['dead'] });
    expect(results[1]).toMatchObject({ deliveryId: 'd2', outcome: 'SENT' });
  });

  it('sendEach ném lỗi cả lệnh (không mã) → mọi delivery trong lệnh đó là TRANSIENT, không ném ra ngoài', async () => {
    const adapter = new PushAdapter();
    (adapter as unknown as { messaging: unknown }).messaging = {
      sendEach: jest.fn().mockRejectedValue(new Error('ECONNRESET'))
    };

    const results = await adapter.send([item('d1', ['t1']), item('d2', ['t2'])]);

    expect(results.map((r) => r.outcome)).toEqual(['TRANSIENT', 'TRANSIENT']);
  });

  it('lỗi của mình (credential sai) → PERMANENT, KHÔNG xoá token nào', async () => {
    const { adapter } = adapterWith(() => ({ success: false, error: { code: 'messaging/mismatched-credential' } }));

    const [result] = await adapter.send([item('d1', ['t1', 't2'])]);

    expect(result).toEqual({
      deliveryId: 'd1',
      outcome: 'PERMANENT',
      error: 'messaging/mismatched-credential',
      deadTargets: []
    });
  });
});
```

- [ ] **Step 4: Chạy, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/notifications/channels`
Expected: FAIL — `Cannot find module './push.adapter'`.

- [ ] **Step 5: Cài đặt PushAdapter**

Tạo `backend/src/modules/notifications/channels/push.adapter.ts`:

```ts
import { Injectable, Logger } from '@nestjs/common';
import { cert, getApp, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import { env } from 'src/config/env';
import { aggregateTokenResults, TokenResult } from '../push-error';
import { ChannelAdapter, ChannelSendItem, ChannelSendResult } from './channel-adapter.interface';

/** Trần của một lệnh `sendEach` (tài liệu Firebase). */
const FCM_BATCH = 500;

/**
 * Kênh PUSH qua FCM. Thiếu hoặc sai credential thì KHÔNG ném lỗi (QĐ-11): ghi WARN một lần, tự
 * đánh dấu mình không sẵn sàng, và dispatcher sẽ đánh FAILED `PUSH_ADAPTER_UNAVAILABLE`.
 *
 * Dùng `sendEach` chứ không phải `sendEachForMulticast`: multicast chỉ gửi CÙNG MỘT nội dung cho
 * nhiều token, mà một mẻ của dispatcher gồm nhiều loại thông báo với nội dung riêng từng người.
 */
@Injectable()
export class PushAdapter implements ChannelAdapter {
  readonly key = 'PUSH';
  private readonly logger = new Logger(PushAdapter.name);
  private messaging: Messaging | null = null;

  constructor() {
    const raw = env.firebase.serviceAccountJson;
    if (!raw) {
      this.logger.warn('FIREBASE_SERVICE_ACCOUNT_JSON chưa cấu hình — kênh PUSH tắt, API vẫn chạy bình thường');
      return;
    }
    try {
      const app = getApps().length > 0 ? getApp() : initializeApp({ credential: cert(JSON.parse(raw)) });
      this.messaging = getMessaging(app);
    } catch (error) {
      this.logger.warn(`Khởi tạo Firebase thất bại, kênh PUSH tắt: ${error instanceof Error ? error.message : error}`);
    }
  }

  isReady(): boolean {
    return this.messaging !== null;
  }

  async send(items: ChannelSendItem[]): Promise<ChannelSendResult[]> {
    // Một tin cho mỗi cặp (delivery, token), rồi cắt thành các lệnh ≤500.
    const flat = items.flatMap((item) => item.targets.map((token) => ({ item, token })));
    const perDelivery = new Map<string, TokenResult[]>(items.map((item) => [item.deliveryId, []]));

    for (let i = 0; i < flat.length; i += FCM_BATCH) {
      const slice = flat.slice(i, i + FCM_BATCH);
      try {
        const response = await this.messaging.sendEach(
          slice.map(({ item, token }) => ({
            token,
            notification: { title: item.title, body: item.body },
            data: item.data,
            android: { ttl: item.ttlMs, priority: 'high' as const }
          }))
        );
        response.responses.forEach((r, index) => {
          perDelivery
            .get(slice[index].item.deliveryId)
            .push({ token: slice[index].token, ok: r.success, code: r.error?.code });
        });
      } catch (error) {
        // Cả lệnh hỏng (đứt mạng, 5xx…) — không phải phán quyết về từng token. Mã (nếu có) quyết định loại lỗi.
        const code = (error as { code?: string }).code;
        for (const { item, token } of slice) perDelivery.get(item.deliveryId).push({ token, ok: false, code });
      }
    }

    return items.map((item) => {
      const verdict = aggregateTokenResults(perDelivery.get(item.deliveryId));
      return { deliveryId: item.deliveryId, outcome: verdict.outcome, error: verdict.error, deadTargets: verdict.deadTokens };
    });
  }
}
```

- [ ] **Step 6: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/notifications/channels && npx tsc --noEmit -p tsconfig.json`
Expected: PASS 7 test; `tsc` không lỗi (xác nhận import `firebase-admin/app` và `firebase-admin/messaging` phân giải được).

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/entities backend/src/modules/notifications/channels
git commit -m "feat(notifications): 5 entity, giao diện adapter và kênh PUSH qua firebase-admin"
```

---

### Task 5: Dispatcher — nhận việc, gửi, ghi kết quả

**Files:**
- Create: `backend/src/test-support/fake-channel-adapter.ts`
- Create: `backend/src/test-support/notification-fixtures.ts`
- Modify: `backend/src/test-support/integration-module.ts`
- Create: `backend/src/modules/notifications/notification-dispatcher.service.ts`
- Test: `backend/src/modules/notifications/notification-dispatcher.integration.spec.ts`

**Interfaces:**
- Consumes: `ChannelAdapter`, `CHANNEL_ADAPTERS`, `ChannelSendItem`, `ChannelSendResult` (Task 4); `BACKOFF_SECONDS`, `MAX_ATTEMPTS` (Task 3).
- Produces:
  - `class NotificationDispatcherService { drain(): Promise<void>; tick(): Promise<void> }` — `drain` **không bao giờ ném lỗi**.
  - `class FakeChannelAdapter implements ChannelAdapter { calls: ChannelSendItem[][]; ready: boolean; decide: (item) => Verdict; sentItemCount: number }`
  - Fixtures: `seedUser(ds)`, `seedDelivery(ds, opts)`, `seedToken(ds, userId, token)`, `getDelivery(ds, id)`.

- [ ] **Step 1: Adapter giả và fixture**

Tạo `backend/src/test-support/fake-channel-adapter.ts`:

```ts
import {
  ChannelAdapter,
  ChannelSendItem,
  ChannelSendResult
} from 'src/modules/notifications/channels/channel-adapter.interface';

type Verdict = Pick<ChannelSendResult, 'outcome'> & Partial<Pick<ChannelSendResult, 'error' | 'deadTargets'>>;

/** Adapter giả cho test: ghi lại mọi lần gọi, quyết định kết quả từng delivery bằng `decide`. */
export class FakeChannelAdapter implements ChannelAdapter {
  readonly calls: ChannelSendItem[][] = [];
  ready = true;

  constructor(
    readonly key = 'PUSH',
    public decide: (item: ChannelSendItem) => Verdict = () => ({ outcome: 'SENT' })
  ) {}

  isReady(): boolean {
    return this.ready;
  }

  send(items: ChannelSendItem[]): Promise<ChannelSendResult[]> {
    this.calls.push(items);
    return Promise.resolve(
      items.map((item) => {
        const verdict = this.decide(item);
        return {
          deliveryId: item.deliveryId,
          outcome: verdict.outcome,
          error: verdict.error ?? null,
          deadTargets: verdict.deadTargets ?? []
        };
      })
    );
  }

  /** Tổng số delivery đã được đưa cho adapter, qua mọi lần gọi. */
  get sentItemCount(): number {
    return this.calls.reduce((total, call) => total + call.length, 0);
  }
}
```

Tạo `backend/src/test-support/notification-fixtures.ts`:

```ts
import { randomUUID } from 'node:crypto';
import { DataSource } from 'typeorm';

export async function seedUser(ds: DataSource): Promise<string> {
  const [row] = await ds.query<{ id: string }[]>(`INSERT INTO users (email, username) VALUES ($1, 'u') RETURNING id`, [
    `u-${randomUUID()}@test.local`
  ]);
  return row.id;
}

export interface SeedDeliveryOptions {
  userId: string;
  type?: string;
  /** Đã đọc hay chưa (QĐ-13). */
  readAt?: Date | null;
  /** Còn bao lâu nữa hết hạn; số âm = đã quá hạn. */
  expiresInMs?: number;
  attempts?: number;
  status?: string;
  /** Mặc định: đã tới hạn từ 5 giây trước. */
  nextAttemptAt?: Date;
}

/** Tạo một thông báo kèm một delivery PUSH bằng SQL thô. */
export async function seedDelivery(
  ds: DataSource,
  o: SeedDeliveryOptions
): Promise<{ notificationId: string; deliveryId: string }> {
  const [n] = await ds.query<{ id: string }[]>(
    `INSERT INTO notifications (user_id, type, title, body, data, expires_at, read_at)
     VALUES ($1, $2, 'Tiêu đề', 'Nội dung', '{"groupId":"g1"}'::jsonb, now() + make_interval(secs => $3::float8 / 1000), $4)
     RETURNING id`,
    [o.userId, o.type ?? 'EXPENSE_CREATED', o.expiresInMs ?? 3_600_000, o.readAt ?? null]
  );
  const [d] = await ds.query<{ id: string }[]>(
    `INSERT INTO notification_deliveries (notification_id, channel_key, status, attempts, next_attempt_at)
     VALUES ($1, 'PUSH', $2, $3, $4) RETURNING id`,
    [n.id, o.status ?? 'PENDING', o.attempts ?? 0, o.nextAttemptAt ?? new Date(Date.now() - 5000)]
  );
  return { notificationId: n.id, deliveryId: d.id };
}

export async function seedToken(ds: DataSource, userId: string, token: string): Promise<void> {
  await ds.query(`INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, 'android')`, [userId, token]);
}

export interface DeliveryRow {
  status: string;
  attempts: number;
  last_error: string | null;
  sent_at: Date | null;
  next_attempt_at: Date;
}

export async function getDelivery(ds: DataSource, id: string): Promise<DeliveryRow> {
  const [row] = await ds.query<DeliveryRow[]>(
    `SELECT status, attempts, last_error, sent_at, next_attempt_at FROM notification_deliveries WHERE id = $1`,
    [id]
  );
  return row;
}

/** n delivery PENDING tới hạn, mỗi cái một người dùng riêng — bằng ba câu lệnh, không vòng lặp. */
export async function seedBulkDeliveries(ds: DataSource, n: number): Promise<void> {
  const tag = `bulk-${randomUUID()}`;
  await ds.query(
    `INSERT INTO users (email, username) SELECT $1::text || '-' || gen_random_uuid() || '@test.local', 'b' FROM generate_series(1, $2::int)`,
    [tag, n]
  );
  await ds.query(
    `INSERT INTO notifications (user_id, type, title, body, expires_at)
     SELECT id, 'EXPENSE_CREATED', 't', 'b', now() + interval '1 hour' FROM users WHERE email LIKE $1`,
    [`${tag}-%`]
  );
  await ds.query(
    `INSERT INTO notification_deliveries (notification_id, channel_key, next_attempt_at)
     SELECT n.id, 'PUSH', now() - interval '5 seconds' FROM notifications n JOIN users u ON u.id = n.user_id WHERE u.email LIKE $1`,
    [`${tag}-%`]
  );
}
```

- [ ] **Step 2: Đăng ký entity thông báo vào `integration-module.ts`**

Trong `backend/src/test-support/integration-module.ts`, thêm import (cạnh các import entity khác):

```ts
import { DeviceTokenEntity } from 'src/modules/notifications/entities/device-token.entity';
import { NotificationChannelEntity } from 'src/modules/notifications/entities/notification-channel.entity';
import { NotificationDeliveryEntity } from 'src/modules/notifications/entities/notification-delivery.entity';
import { NotificationPreferenceEntity } from 'src/modules/notifications/entities/notification-preference.entity';
import { NotificationEntity } from 'src/modules/notifications/entities/notification.entity';
```

và thêm vào mảng `ENTITIES` (sau `IdempotencyKeyEntity`):

```ts
  IdempotencyKeyEntity,
  NotificationChannelEntity,
  DeviceTokenEntity,
  NotificationPreferenceEntity,
  NotificationEntity,
  NotificationDeliveryEntity
```

- [ ] **Step 3: Viết test dispatcher (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notification-dispatcher.integration.spec.ts`:

```ts
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { PostgresQueryRunner } from 'typeorm/driver/postgres/PostgresQueryRunner';
import { FakeChannelAdapter } from 'src/test-support/fake-channel-adapter';
import { createIntegrationModule } from 'src/test-support/integration-module';
import {
  getDelivery,
  seedBulkDeliveries,
  seedDelivery,
  seedToken,
  seedUser
} from 'src/test-support/notification-fixtures';
import { CHANNEL_ADAPTERS } from './channels/channel-adapter.interface';
import { NotificationDispatcherService } from './notification-dispatcher.service';

describe('NotificationDispatcherService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let dispatcher: NotificationDispatcherService;
  let adapter: FakeChannelAdapter;

  beforeAll(async () => {
    adapter = new FakeChannelAdapter();
    moduleRef = await createIntegrationModule({
      providers: [NotificationDispatcherService, { provide: CHANNEL_ADAPTERS, useValue: [adapter] }]
    });
    ds = moduleRef.get(DataSource);
    dispatcher = moduleRef.get(NotificationDispatcherService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  beforeEach(async () => {
    // drain nhận MỌI dòng PENDING trong DB — dọn hàng đợi để test không dẫm lên dòng của test khác.
    await ds.query(`DELETE FROM notification_deliveries`);
    adapter.calls.length = 0;
    adapter.ready = true;
    adapter.decide = () => ({ outcome: 'SENT' });
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('gửi thành công → SENT, có sent_at, attempts = 1', async () => {
    const userId = await seedUser(ds);
    await seedToken(ds, userId, 'tok-1');
    const { deliveryId } = await seedDelivery(ds, { userId });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SENT', attempts: 1, last_error: null });
    expect((await getDelivery(ds, deliveryId)).sent_at).toBeInstanceOf(Date);
    expect(adapter.calls[0][0]).toMatchObject({
      deliveryId,
      userId,
      title: 'Tiêu đề',
      data: { groupId: 'g1' },
      targets: ['tok-1']
    });
  });

  it('quá hạn → EXPIRED, không gọi adapter, không tính là lỗi (QĐ-6)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), expiresInMs: -1000 });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'EXPIRED', last_error: null });
    expect(adapter.calls).toHaveLength(0);
  });

  it('đã đọc rồi → SKIPPED, không gọi adapter (QĐ-13)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), readAt: new Date() });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SKIPPED', last_error: null });
    expect(adapter.calls).toHaveLength(0);
  });

  it('token chết → xoá token khỏi device_tokens, delivery FAILED, không thử lại (QĐ-5)', async () => {
    const userId = await seedUser(ds);
    await seedToken(ds, userId, 'tok-dead');
    const { deliveryId } = await seedDelivery(ds, { userId });
    adapter.decide = () => ({
      outcome: 'PERMANENT',
      error: 'messaging/registration-token-not-registered',
      deadTargets: ['tok-dead']
    });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      last_error: 'messaging/registration-token-not-registered'
    });
    const tokens = await ds.query(`SELECT 1 FROM device_tokens WHERE token = 'tok-dead'`);
    expect(tokens).toHaveLength(0);
  });

  it('lỗi vĩnh viễn → FAILED kèm mã lỗi, ghi log ERROR', async () => {
    const errorLog = jest.spyOn(moduleRef.get(NotificationDispatcherService)['logger'], 'error').mockImplementation();
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => ({ outcome: 'PERMANENT', error: 'messaging/invalid-payload' });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'FAILED', last_error: 'messaging/invalid-payload' });
    expect(errorLog).toHaveBeenCalledWith(expect.stringContaining('messaging/invalid-payload'));
  });

  it('lỗi thoáng qua lần 1 → vẫn PENDING, mốc thử lại lùi ~30 giây, drain kế tiếp chưa nhận lại', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => ({ outcome: 'TRANSIENT', error: 'messaging/server-unavailable' });

    await dispatcher.drain();
    await dispatcher.drain();

    const row = await getDelivery(ds, deliveryId);
    expect(row).toMatchObject({ status: 'PENDING', attempts: 1 });
    const waitMs = row.next_attempt_at.getTime() - Date.now();
    expect(waitMs).toBeGreaterThan(20_000);
    expect(waitMs).toBeLessThanOrEqual(30_000);
    expect(adapter.calls).toHaveLength(1);
  });

  it('lỗi thoáng qua ở lần thứ 5 → FAILED: không còn lần 6 để mốc kế tiếp trỏ tới', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), attempts: 4 });
    adapter.decide = () => ({ outcome: 'TRANSIENT', error: 'messaging/server-unavailable' });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      attempts: 5,
      last_error: 'messaging/server-unavailable'
    });
  });

  it('dòng đã thử 5 lần mà tiến trình chết trước khi ghi kết quả → FAILED MAX_ATTEMPTS, không crash câu nhận việc', async () => {
    // attempts = 5 vẫn PENDING: lần nhận kế tiếp là lần 6, mà BACKOFF_SECONDS[5] là NULL.
    // Thiếu COALESCE thì next_attempt_at = NULL, vi phạm NOT NULL và MỌI lượt drain đều hỏng từ đó.
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds), attempts: 5 });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'FAILED', last_error: 'MAX_ATTEMPTS' });
    expect(adapter.calls).toHaveLength(0);
  });

  it('nhận việc xong mà tiến trình chết → dòng vẫn PENDING, mốc đã lùi, tự được nhận lại đúng mốc (QĐ-15)', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher['claim'](); // "tiến trình chết" ngay sau câu nhận việc, trước khi gọi adapter

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 1 });
    await dispatcher.drain();
    expect(adapter.calls).toHaveLength(0); // mốc chưa tới → chưa ai lấy lại

    await ds.query(`UPDATE notification_deliveries SET next_attempt_at = now() - interval '1 second' WHERE id = $1`, [
      deliveryId
    ]);
    await dispatcher.drain();
    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SENT', attempts: 2 });
  });

  it('admin tắt kênh → dòng của kênh đó không được nhận', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    await ds.query(`UPDATE notification_channels SET enabled = false WHERE key = 'PUSH'`);
    try {
      await dispatcher.drain();
    } finally {
      await ds.query(`UPDATE notification_channels SET enabled = true WHERE key = 'PUSH'`);
    }

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 0 });
    expect(adapter.calls).toHaveLength(0);
  });

  it('adapter chưa sẵn sàng (thiếu credential Firebase) → FAILED PUSH_ADAPTER_UNAVAILABLE (QĐ-11)', async () => {
    adapter.ready = false;
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({
      status: 'FAILED',
      last_error: 'PUSH_ADAPTER_UNAVAILABLE'
    });
    expect(adapter.calls).toHaveLength(0);
  });

  it('adapter ném lỗi đồng bộ → coi là thoáng qua, drain không ném ra ngoài', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    adapter.decide = () => {
      throw new Error('bug trong adapter');
    };

    await expect(dispatcher.drain()).resolves.toBeUndefined();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'PENDING', attempts: 1 });
  });

  it('lỗi ở bước nhận việc → drain không ném, cờ isDraining được nhả, lượt sau vẫn chạy', async () => {
    const { deliveryId } = await seedDelivery(ds, { userId: await seedUser(ds) });
    jest.spyOn(dispatcher as unknown as { claim: () => Promise<unknown> }, 'claim').mockRejectedValueOnce(new Error('db down'));
    jest.spyOn(dispatcher['logger'], 'error').mockImplementation();

    await expect(dispatcher.drain()).resolves.toBeUndefined();
    await dispatcher.drain();

    expect(await getDelivery(ds, deliveryId)).toMatchObject({ status: 'SENT' });
  });

  it('hai drain chạy chồng nhau → mỗi delivery được gửi đúng MỘT lần', async () => {
    for (let i = 0; i < 3; i++) await seedDelivery(ds, { userId: await seedUser(ds) });

    await Promise.all([dispatcher.drain(), dispatcher.drain()]);

    expect(adapter.sentItemCount).toBe(3);
  });

  it('gom các delivery cùng kênh vào MỘT lần gọi adapter', async () => {
    for (let i = 0; i < 3; i++) await seedDelivery(ds, { userId: await seedUser(ds) });

    await dispatcher.drain();

    expect(adapter.calls).toHaveLength(1);
    expect(adapter.calls[0]).toHaveLength(3);
  });

  it('tick() nuốt mọi lỗi — lớp 4 của spec Mục 7.2', async () => {
    jest.spyOn(dispatcher, 'drain').mockRejectedValueOnce(new Error('bất ngờ'));
    jest.spyOn(dispatcher['logger'], 'error').mockImplementation();

    await expect(dispatcher.tick()).resolves.toBeUndefined();
  });

  it('một mẻ 500 delivery tốn một số câu lệnh SQL cố định, không tỉ lệ với 500 (QĐ-16)', async () => {
    await seedBulkDeliveries(ds, 500);
    const querySpy = jest.spyOn(PostgresQueryRunner.prototype, 'query');

    await dispatcher.drain();

    // nhận việc + nạp token + ghi SENT + lần nhận việc cuối (rỗng) = 4
    expect(querySpy.mock.calls.length).toBeLessThanOrEqual(6);
    expect(adapter.sentItemCount).toBe(500);
    const [{ sent }] = await ds.query<{ sent: string }[]>(
      `SELECT count(*) AS sent FROM notification_deliveries WHERE status = 'SENT'`
    );
    expect(sent).toBe('500');
  });
});
```

- [ ] **Step 4: Chạy, xác nhận thất bại**

Run: `cd backend && npm run test:integration -- notification-dispatcher`
Expected: FAIL — `Cannot find module './notification-dispatcher.service'`.

- [ ] **Step 5: Cài đặt dispatcher**

Tạo `backend/src/modules/notifications/notification-dispatcher.service.ts`:

```ts
import { Inject, Injectable, Logger } from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { InjectDataSource } from '@nestjs/typeorm';
import { DataSource } from 'typeorm';
import { CHANNEL_ADAPTERS, ChannelAdapter, ChannelSendItem, ChannelSendResult } from './channels/channel-adapter.interface';
import { BACKOFF_SECONDS, MAX_ATTEMPTS } from './push-error';

/** Trần của một lệnh gửi FCM; cũng là cỡ mẻ nhận việc. */
const CLAIM_BATCH = 500;

/**
 * Nhận việc (QĐ-15): MỘT câu lệnh tự commit, vừa lấy ra vừa đánh dấu. Chỉ SELECT rồi commit là nhả
 * khoá mà không để lại dấu vết — dòng vẫn PENDING và vẫn tới hạn nên lượt sau lại lấy trúng và gửi trùng.
 * Đẩy `next_attempt_at` tới mốc backoff kế tiếp chính là cái dấu đó, và cũng là thứ khiến tiến trình
 * chết giữa chừng tự được thử lại — không cần trạng thái SENDING hay job dọn dòng kẹt.
 *
 * `COALESCE(..., 1800)`: dòng đã nhận 5 lần mà chưa ghi được kết quả sẽ được nhận lần 6; mảng chỉ có 5
 * phần tử nên `[6]` là NULL, mà `next_attempt_at` NOT NULL — thiếu COALESCE thì câu này hỏng với MỌI lượt.
 */
const CLAIM_SQL = `
  WITH claimed AS (
    UPDATE notification_deliveries d
    SET attempts = d.attempts + 1,
        next_attempt_at = now() + make_interval(secs => COALESCE(($1::int[])[d.attempts + 1], 1800))
    WHERE d.id IN (
      SELECT id FROM notification_deliveries
      WHERE status = 'PENDING' AND next_attempt_at <= now()
        AND channel_key IN (SELECT key FROM notification_channels WHERE enabled)
      ORDER BY next_attempt_at
      LIMIT $2
      FOR UPDATE SKIP LOCKED
    )
    RETURNING d.id, d.notification_id, d.channel_key, d.attempts
  )
  SELECT c.id, c.channel_key, c.attempts, n.user_id, n.title, n.body, n.data, n.expires_at, n.read_at
  FROM claimed c JOIN notifications n ON n.id = c.notification_id
`;

interface ClaimedRow {
  id: string;
  channel_key: string;
  attempts: number;
  user_id: string;
  title: string;
  body: string;
  data: Record<string, string>;
  expires_at: Date;
  read_at: Date | null;
}

type FinalStatus = 'FAILED' | 'EXPIRED' | 'SKIPPED';

interface FinalRow {
  id: string;
  status: FinalStatus;
  error: string | null;
}

@Injectable()
export class NotificationDispatcherService {
  private readonly logger = new Logger(NotificationDispatcherService.name);
  private isDraining = false;

  constructor(
    @InjectDataSource() private readonly ds: DataSource,
    @Inject(CHANNEL_ADAPTERS) private readonly adapters: ChannelAdapter[]
  ) {}

  /** Lưới an toàn (QĐ-3): nhặt những dòng mà lời gọi trực tiếp sau commit đã lỡ. */
  @Cron(CronExpression.EVERY_30_SECONDS)
  async tick(): Promise<void> {
    // Lớp 4 của spec Mục 7.2: lỗi ném ra từ một @Cron async không ai bắt là unhandledRejection.
    try {
      await this.drain();
    } catch (error) {
      this.logger.error('Lượt quét thông báo hỏng', error);
    }
  }

  /**
   * Vòng rút cạn (QĐ-4): chạy liên tục tới khi hết dòng tới hạn. KHÔNG BAO GIỜ ném lỗi.
   *
   * ponytail: cờ `isDraining` hiện chỉ để hai vòng khỏi cùng gõ cửa DB — chống gửi trùng là việc của
   * câu nhận việc nguyên tử. Chạy nhiều instance thì mỗi instance một cờ, và `SKIP LOCKED` lo phần còn lại.
   */
  async drain(): Promise<void> {
    if (this.isDraining) return;
    this.isDraining = true;
    try {
      for (;;) {
        const claimed = await this.claim();
        if (claimed.length === 0) break;
        await this.process(claimed);
      }
    } catch (error) {
      this.logger.error('Vòng rút cạn thông báo hỏng', error);
    } finally {
      // Quên nhả cờ thì một lỗi duy nhất làm cổng ngừng gửi vĩnh viễn mà không có dấu hiệu gì.
      this.isDraining = false;
    }
  }

  private claim(): Promise<ClaimedRow[]> {
    return this.ds.query<ClaimedRow[]>(CLAIM_SQL, [[...BACKOFF_SECONDS], CLAIM_BATCH]);
  }

  private async process(rows: ClaimedRow[]): Promise<void> {
    const now = Date.now();
    const final: FinalRow[] = [];
    const sent: string[] = [];
    const deadTokens: string[] = [];
    const byChannel = new Map<string, ClaimedRow[]>();

    for (const row of rows) {
      if (row.attempts > MAX_ATTEMPTS) final.push({ id: row.id, status: 'FAILED', error: 'MAX_ATTEMPTS' });
      else if (row.expires_at.getTime() <= now) final.push({ id: row.id, status: 'EXPIRED', error: null });
      else if (row.read_at !== null) final.push({ id: row.id, status: 'SKIPPED', error: null }); // QĐ-13
      else byChannel.set(row.channel_key, [...(byChannel.get(row.channel_key) ?? []), row]);
    }

    const permanentByCode = new Map<string, number>();

    for (const [channelKey, group] of byChannel) {
      const adapter = this.adapters.find((a) => a.key === channelKey);
      if (!adapter || !adapter.isReady()) {
        for (const row of group) final.push({ id: row.id, status: 'FAILED', error: `${channelKey}_ADAPTER_UNAVAILABLE` });
        continue;
      }

      const results = await this.sendGroup(adapter, group, now);
      const attemptsById = new Map(group.map((row) => [row.id, row.attempts]));

      for (const result of results) {
        deadTokens.push(...result.deadTargets);
        if (result.outcome === 'SENT') {
          sent.push(result.deliveryId);
        } else if (result.outcome === 'PERMANENT') {
          final.push({ id: result.deliveryId, status: 'FAILED', error: result.error });
          permanentByCode.set(result.error, (permanentByCode.get(result.error) ?? 0) + 1);
        } else if (attemptsById.get(result.deliveryId) >= MAX_ATTEMPTS) {
          // Thoáng qua ở lần cuối: không còn lần sau để mốc đã đặt sẵn trỏ tới → phải ghi FAILED.
          final.push({ id: result.deliveryId, status: 'FAILED', error: result.error ?? 'MAX_ATTEMPTS' });
        }
        // Thoáng qua ở lần 1–4: KHÔNG ghi gì. Mốc thử lại đã được đặt lúc nhận việc.
      }
    }

    // Gộp theo mã lỗi: broadcast mà credential sai thì không được ghi 5.000 dòng log giống hệt nhau.
    for (const [code, count] of permanentByCode) {
      this.logger.error(`Gửi thông báo thất bại vĩnh viễn: ${code} (${count} delivery)`);
    }

    await this.record(sent, final, deadTokens);
  }

  private async sendGroup(adapter: ChannelAdapter, group: ClaimedRow[], now: number): Promise<ChannelSendResult[]> {
    const targets = await this.loadTargets(group.map((row) => row.user_id));
    const items: ChannelSendItem[] = group.map((row) => ({
      deliveryId: row.id,
      userId: row.user_id,
      title: row.title,
      body: row.body,
      data: row.data,
      ttlMs: Math.max(1000, row.expires_at.getTime() - now),
      targets: targets.get(row.user_id) ?? []
    }));

    try {
      return await adapter.send(items);
    } catch (error) {
      // Adapter ném ra là bug của adapter chứ không phải phán quyết về từng người → coi là thoáng qua.
      this.logger.error(`Adapter ${adapter.key} ném lỗi`, error);
      return items.map((item) => ({
        deliveryId: item.deliveryId,
        outcome: 'TRANSIENT' as const,
        error: 'ADAPTER_THREW',
        deadTargets: []
      }));
    }
  }

  private async loadTargets(userIds: string[]): Promise<Map<string, string[]>> {
    const rows = await this.ds.query<{ user_id: string; token: string }[]>(
      `SELECT user_id, token FROM device_tokens WHERE user_id = ANY($1::uuid[])`,
      [userIds]
    );
    const byUser = new Map<string, string[]>();
    for (const row of rows) byUser.set(row.user_id, [...(byUser.get(row.user_id) ?? []), row.token]);
    return byUser;
  }

  /**
   * Ghi kết quả theo MẺ (QĐ-16): tối đa ba câu lệnh cho cả 500 dòng.
   * ponytail: ghi kết quả hỏng sau khi FCM đã gửi thì dòng vẫn PENDING và sẽ được gửi lại — chấp nhận
   * "ít nhất một lần". Chống trùng tuyệt đối cần FCM idempotency key, chưa đáng ở quy mô này.
   */
  private async record(sent: string[], final: FinalRow[], deadTokens: string[]): Promise<void> {
    if (sent.length > 0) {
      await this.ds.query(
        `UPDATE notification_deliveries SET status = 'SENT', sent_at = now(), last_error = NULL WHERE id = ANY($1::uuid[])`,
        [sent]
      );
    }
    if (final.length > 0) {
      await this.ds.query(
        `UPDATE notification_deliveries d SET status = v.status, last_error = v.err
         FROM unnest($1::uuid[], $2::text[], $3::text[]) AS v(id, status, err)
         WHERE d.id = v.id`,
        [final.map((f) => f.id), final.map((f) => f.status), final.map((f) => f.error)]
      );
    }
    if (deadTokens.length > 0) {
      await this.ds.query(`DELETE FROM device_tokens WHERE token = ANY($1::text[])`, [deadTokens]);
    }
  }
}
```

- [ ] **Step 6: Chạy lại, xác nhận qua**

Run: `cd backend && npm run test:integration -- notification-dispatcher`
Expected: PASS, 17 test. Nếu test "mẻ 500" báo số câu lệnh lớn hơn 6, đếm lại: nhận việc, nạp token, ghi SENT, nhận việc lần cuối là 4 — dư ra nghĩa là có vòng lặp gọi DB lọt vào `process`.

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/test-support backend/src/modules/notifications/notification-dispatcher.service.ts backend/src/modules/notifications/notification-dispatcher.integration.spec.ts
git commit -m "feat(notifications): dispatcher nhận việc nguyên tử, phân loại lỗi và ghi kết quả theo mẻ"
```

---

### Task 6: NotificationsService — xếp hàng sau commit

**Files:**
- Create: `backend/src/modules/notifications/notifications.service.ts`
- Modify: `backend/src/test-support/integration-module.ts`
- Test: `backend/src/modules/notifications/notifications.service.integration.spec.ts`

**Interfaces:**
- Consumes: `NotificationDispatcherService.drain()` (Task 5); `NotificationEntity` (Task 4); `ttlMsOf`, `MANDATORY_TYPES`, `NotificationType` (Task 3).
- Produces:
  - `interface EnqueueInput { type: NotificationType; recipientIds: string[]; title: string; body: string; data?: Record<string, string> }`
  - `NotificationsService.notifyAfterCommit(build: () => Promise<EnqueueInput[]>): void` — **không bao giờ ném**
  - `NotificationsService.enqueue(input: EnqueueInput): Promise<{ inbox: number; push: number }>`
  - `NotificationsService.broadcast(title: string, body: string): Promise<{ inbox: number; push: number }>`

- [ ] **Step 1: Cho `createIntegrationModule` biết về NotificationsService**

Trong `backend/src/test-support/integration-module.ts`, thêm import:

```ts
import { NotificationDispatcherService } from 'src/modules/notifications/notification-dispatcher.service';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
```

và trong mảng `providers` của `Test.createTestingModule`, thêm **trước** `...(opts?.providers ?? [])`:

```ts
      NotificationsService,
      // Dispatcher mặc định là bản "câm": các test nghiệp vụ không muốn thấy hàng đợi bị rút hết giữa chừng.
      // Test của dispatcher truyền bản thật qua `opts.providers` (provider khai sau thắng).
      { provide: NotificationDispatcherService, useValue: { drain: () => Promise.resolve() } },
```

- [ ] **Step 2: Viết test (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notifications.service.integration.spec.ts`:

```ts
import { Injectable, Logger } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { PostgresQueryRunner } from 'typeorm/driver/postgres/PostgresQueryRunner';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { EnqueueInput, NotificationsService } from './notifications.service';

const input = (userId: string, over: Partial<EnqueueInput> = {}): EnqueueInput => ({
  type: 'EXPENSE_CREATED',
  recipientIds: [userId],
  title: 'Khoản chi mới',
  body: 'Ăn trưa · 90.000đ',
  data: { groupId: 'g1' },
  ...over
});

/** Ba cách gọi notifyAfterCommit: trong transaction (commit), trong transaction (rollback), và không có transaction. */
@Injectable()
class Fixture {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly ds: DataSource
  ) {}

  @Transactional()
  async commitThen(userId: string): Promise<void> {
    await this.ds.query('SELECT 1');
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
  }

  @Transactional()
  async rollbackThen(userId: string): Promise<void> {
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
    throw new Error('nghiệp vụ hỏng');
  }

  withoutTransaction(userId: string): void {
    this.notifications.notifyAfterCommit(() => Promise.resolve([input(userId)]));
  }
}

describe('NotificationsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let notifications: NotificationsService;
  let fixture: Fixture;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [Fixture] });
    ds = moduleRef.get(DataSource);
    notifications = moduleRef.get(NotificationsService);
    fixture = moduleRef.get(Fixture);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const inboxOf = (userId: string) => ds.query(`SELECT id, type FROM notifications WHERE user_id = $1`, [userId]);
  const deliveriesOf = (userId: string) =>
    ds.query(
      `SELECT d.status, d.channel_key FROM notification_deliveries d
       JOIN notifications n ON n.id = d.notification_id WHERE n.user_id = $1`,
      [userId]
    );

  describe('enqueue', () => {
    it('ghi hộp thư cho mọi người nhận và delivery PENDING cho người bật PUSH', async () => {
      const [a, b] = [await seedUser(ds), await seedUser(ds)];

      const result = await notifications.enqueue(input(a, { recipientIds: [a, b] }));

      expect(result).toEqual({ inbox: 2, push: 2 });
      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(b)).toEqual([{ status: 'PENDING', channel_key: 'PUSH' }]);
    });

    it('người nhận trùng lặp chỉ được tính một lần', async () => {
      const a = await seedUser(ds);

      const result = await notifications.enqueue(input(a, { recipientIds: [a, a, a] }));

      expect(result.inbox).toBe(1);
    });

    it('người đã tắt PUSH cho loại đó: VẪN có hộp thư, KHÔNG có delivery (QĐ-8)', async () => {
      const a = await seedUser(ds);
      await ds.query(
        `INSERT INTO notification_preferences (user_id, channel_key, type, enabled) VALUES ($1, 'PUSH', 'EXPENSE_CREATED', false)`,
        [a]
      );

      const result = await notifications.enqueue(input(a));

      expect(result).toEqual({ inbox: 1, push: 0 });
      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(a)).toHaveLength(0);
    });

    it('DEBT_REMINDER bắt buộc: dòng cài đặt enabled=false vẫn không tắt được (lớp thứ hai của luật)', async () => {
      const a = await seedUser(ds);
      await ds.query(
        `INSERT INTO notification_preferences (user_id, channel_key, type, enabled) VALUES ($1, 'PUSH', 'DEBT_REMINDER', false)`,
        [a]
      );

      const result = await notifications.enqueue(input(a, { type: 'DEBT_REMINDER' }));

      expect(result.push).toBe(1);
    });

    it('admin tắt kênh → không sinh delivery cho kênh đó', async () => {
      const a = await seedUser(ds);
      await ds.query(`UPDATE notification_channels SET enabled = false WHERE key = 'PUSH'`);
      try {
        await notifications.enqueue(input(a));
      } finally {
        await ds.query(`UPDATE notification_channels SET enabled = true WHERE key = 'PUSH'`);
      }

      expect(await inboxOf(a)).toHaveLength(1);
      expect(await deliveriesOf(a)).toHaveLength(0);
    });

    it('hạn dùng tính theo loại: SYSTEM_ANNOUNCEMENT 7 ngày', async () => {
      const a = await seedUser(ds);
      await notifications.enqueue(input(a, { type: 'SYSTEM_ANNOUNCEMENT' }));

      const [{ days }] = await ds.query<{ days: number }[]>(
        `SELECT round(extract(epoch FROM (expires_at - created_at)) / 86400)::int AS days FROM notifications WHERE user_id = $1`,
        [a]
      );
      expect(days).toBe(7);
    });

    it('1.000 người nhận chỉ tốn một số ít câu lệnh SQL, không tỉ lệ với 1.000 (QĐ-16)', async () => {
      const ids = (
        await ds.query<{ id: string }[]>(
          `INSERT INTO users (email, username)
           SELECT 'q16-' || gen_random_uuid() || '@test.local', 'q' FROM generate_series(1, 1000) RETURNING id`
        )
      ).map((row) => row.id);
      const querySpy = jest.spyOn(PostgresQueryRunner.prototype, 'query');

      const result = await notifications.enqueue(input(ids[0], { recipientIds: ids }));

      expect(result).toEqual({ inbox: 1000, push: 1000 });
      // repo.save(mảng) sẽ ra ~1.000 câu lệnh. Đúng thì là 2: INSERT nhiều VALUES + INSERT … SELECT.
      expect(querySpy.mock.calls.length).toBeLessThanOrEqual(4);
    });

    it('một mẻ ghi hộp thư hỏng → ghi log, trả 0 cho mẻ đó, không ném', async () => {
      const a = await seedUser(ds);
      jest.spyOn(notifications['notificationRepo'], 'insert').mockRejectedValueOnce(new Error('mẻ hỏng'));
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      await expect(notifications.enqueue(input(a))).resolves.toEqual({ inbox: 0, push: 0 });
      expect(errorLog).toHaveBeenCalled();
    });
  });

  describe('notifyAfterCommit', () => {
    it('trong @Transactional và commit → thông báo được xếp hàng SAU commit (QĐ-2)', async () => {
      const a = await seedUser(ds);

      await fixture.commitThen(a);

      await eventually(async () => expect(await inboxOf(a)).toHaveLength(1));
    });

    it('trong @Transactional và ROLLBACK → không có dòng thông báo nào (QĐ-2)', async () => {
      const a = await seedUser(ds);

      await expect(fixture.rollbackThen(a)).rejects.toThrow('nghiệp vụ hỏng');
      await new Promise((resolve) => setTimeout(resolve, 300)); // đủ để hook sai (nếu có) kịp bắn

      expect(await inboxOf(a)).toHaveLength(0);
    });

    it('gọi từ nơi KHÔNG có @Transactional vẫn chạy, không ném (QĐ-14) — ca của friendships.service', async () => {
      const a = await seedUser(ds);

      expect(() => fixture.withoutTransaction(a)).not.toThrow();

      await eventually(async () => expect(await inboxOf(a)).toHaveLength(1));
    });

    it('thunk reject → chỉ ghi log, không ném ra ngoài', async () => {
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      expect(() => notifications.notifyAfterCommit(() => Promise.reject(new Error('tra cứu hỏng')))).not.toThrow();

      await eventually(async () => expect(errorLog).toHaveBeenCalled());
    });

    it('thunk ném ĐỒNG BỘ → vẫn không ném ra ngoài (việc dựng nội dung nằm trong vùng được bọc)', async () => {
      const errorLog = jest.spyOn(Logger.prototype, 'error').mockImplementation();

      expect(() =>
        notifications.notifyAfterCommit(() => {
          throw new Error('ném đồng bộ');
        })
      ).not.toThrow();

      await eventually(async () => expect(errorLog).toHaveBeenCalled());
    });

    it('thunk trả mảng rỗng → không ghi gì, không kích dispatcher', async () => {
      const drain = jest.spyOn(moduleRef.get(NotificationsService)['dispatcher'], 'drain');

      notifications.notifyAfterCommit(() => Promise.resolve([]));
      await new Promise((resolve) => setTimeout(resolve, 100));

      expect(drain).not.toHaveBeenCalled();
    });
  });

  describe('broadcast', () => {
    beforeAll(async () => {
      // Đảm bảo có hơn một mẻ (mẻ = 1.000) để test "mẻ hỏng thì chạy tiếp" có nghĩa.
      await ds.query(
        `INSERT INTO users (email, username)
         SELECT 'bc-' || gen_random_uuid() || '@test.local', 'b' FROM generate_series(1, 1200)`
      );
    });

    const activeUsers = async () =>
      Number((await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM users WHERE status = 'ACTIVE'`))[0].n);

    it('ghi hộp thư cho MỌI người dùng đang hoạt động và trả số thật', async () => {
      const total = await activeUsers();

      const result = await notifications.broadcast('Bảo trì', 'Hệ thống bảo trì lúc 2h sáng');

      expect(result.inbox).toBe(total);
      expect(result.push).toBeLessThanOrEqual(total);
    });

    it('một mẻ hỏng → các mẻ còn lại VẪN ghi, trả số thật nhỏ hơn tổng (spec Mục 9.2)', async () => {
      const total = await activeUsers();
      jest.spyOn(notifications['notificationRepo'], 'insert').mockRejectedValueOnce(new Error('mẻ đầu hỏng'));
      jest.spyOn(Logger.prototype, 'error').mockImplementation();

      const result = await notifications.broadcast('Bảo trì', 'Lần hai');

      expect(result.inbox).toBe(total - 1000);
    });
  });
});
```

- [ ] **Step 3: Chạy, xác nhận thất bại**

Run: `cd backend && npm run test:integration -- notifications.service`
Expected: FAIL — `Cannot find module './notifications.service'`.

- [ ] **Step 4: Cài đặt `NotificationsService`**

Tạo `backend/src/modules/notifications/notifications.service.ts`:

```ts
import { randomUUID } from 'node:crypto';
import { Injectable, Logger } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { runOnTransactionCommit } from 'typeorm-transactional';
import { MANDATORY_TYPES, NotificationType, ttlMsOf } from './constants/notification-type.constant';
import { NotificationEntity } from './entities/notification.entity';
import { NotificationDispatcherService } from './notification-dispatcher.service';

export interface EnqueueInput {
  type: NotificationType;
  recipientIds: string[];
  title: string;
  body: string;
  /** Tham số deep link. Giá trị phải là chuỗi (ràng buộc của FCM `data`). */
  data?: Record<string, string>;
}

/**
 * Cỡ mẻ ghi (QĐ-16). Không bị ép bởi trần 65.535 tham số của Postgres (1.000 dòng × 7 cột = 7.000) mà
 * chọn cho thoải mái bộ nhớ và độ dài câu lệnh — xem Mục 4.5 của spec.
 */
const CHUNK = 1000;

/**
 * Xếp hàng delivery, lọc cài đặt NGAY TRONG câu ghi — dữ liệu không rời máy chủ CSDL (spec Mục 4.2).
 * Vế `OR type = ANY($2)` là lớp thứ hai cho loại bắt buộc: một dòng cài đặt rác không được phép
 * tắt thông báo nhắc nợ. `ON CONFLICT DO NOTHING` làm câu này an toàn khi chạy lại.
 */
const DELIVERY_SQL = `
  INSERT INTO notification_deliveries (notification_id, channel_key, status, next_attempt_at)
  SELECT n.id, c.key, 'PENDING', now()
  FROM notifications n
  CROSS JOIN notification_channels c
  LEFT JOIN notification_preferences p
    ON p.user_id = n.user_id AND p.channel_key = c.key AND p.type = n.type
  WHERE n.id = ANY($1::uuid[])
    AND c.enabled
    AND (COALESCE(p.enabled, true) OR n.type = ANY($2::text[]))
  ON CONFLICT (notification_id, channel_key) DO NOTHING
  RETURNING id
`;

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(
    @InjectRepository(NotificationEntity) private readonly notificationRepo: Repository<NotificationEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly dispatcher: NotificationDispatcherService
  ) {}

  /**
   * ĐIỂM VÀO DUY NHẤT cho mọi module nghiệp vụ (QĐ-14). KHÔNG BAO GIỜ ném lỗi.
   *
   * Nhận một HÀM dựng nội dung chứ không nhận dữ liệu đã dựng sẵn: nếu điểm gọi tự tra thành viên nhóm
   * hay tên người dùng trước khi gọi, một truy vấn lỗi ở bước chuẩn bị đó vẫn ném thẳng vào request
   * nghiệp vụ. Với hàm, mọi truy vấn phụ nằm sau `.catch`.
   *
   * Khuôn của `LedgerService.appendAfterCommit`: `runOnTransactionCommit` ném lỗi đồng bộ khi gọi ngoài
   * `@Transactional()`; khi đó không có transaction nào để chờ, `save()` đứng trước đã commit xong nên
   * chạy luôn là đúng thời điểm.
   *
   * ponytail: nếu tiến trình chết đúng giữa lúc commit và lúc ghi dòng thì thông báo mất im lặng (spec
   * Mục 8.1). Cửa sổ cỡ micro-giây, và hướng hỏng đúng chiều — mất một thông báo nhẹ hơn hẳn việc bắn
   * thông báo về dữ liệu đã rollback. Cần chữa thì thêm lượt quét đối soát.
   */
  notifyAfterCommit(build: () => Promise<EnqueueInput[]>): void {
    const fire = () => {
      // Promise.resolve().then(build): thunk ném ĐỒNG BỘ cũng thành promise reject, không văng ra ngoài.
      void Promise.resolve()
        .then(build)
        .then((inputs) => this.enqueueAll(inputs))
        .catch((error: unknown) => this.logger.error('Xếp hàng thông báo thất bại', error));
    };
    try {
      runOnTransactionCommit(fire);
    } catch {
      fire();
    }
  }

  /**
   * Ghi hộp thư + xếp hàng delivery cho một danh sách người nhận, chia mẻ. Không ném: mẻ nào hỏng thì
   * ghi log rồi chạy tiếp mẻ sau, và kết quả trả về là số dòng GHI ĐƯỢC THẬT.
   */
  async enqueue(input: EnqueueInput): Promise<{ inbox: number; push: number }> {
    const recipientIds = [...new Set(input.recipientIds)];
    const total = { inbox: 0, push: 0 };
    for (let i = 0; i < recipientIds.length; i += CHUNK) {
      const chunk = await this.insertChunk(input, recipientIds.slice(i, i + CHUNK));
      total.inbox += chunk.inbox;
      total.push += chunk.push;
    }
    return total;
  }

  /**
   * Thông báo hệ thống tới mọi người dùng đang hoạt động (spec Mục 9.2). CỐ Ý không bọc cả đợt trong một
   * transaction: ghi được 499 dòng rồi dòng 500 hỏng mà rollback cả 499 là đổi một hỏng nhỏ lấy một hỏng
   * to — với broadcast, thành công một phần tốt hơn hẳn thất bại toàn phần.
   *
   * Đọc id theo con trỏ (keyset), mỗi lần ≤1.000 id vào bộ nhớ, rồi đi qua đúng đường `enqueue` — không
   * viết thêm một đường ghi thứ hai.
   */
  async broadcast(title: string, body: string): Promise<{ inbox: number; push: number }> {
    const total = { inbox: 0, push: 0 };
    let after = '00000000-0000-0000-0000-000000000000';
    for (;;) {
      const rows = await this.ds.query<{ id: string }[]>(
        `SELECT id FROM users WHERE status = 'ACTIVE' AND id > $1::uuid ORDER BY id LIMIT $2`,
        [after, CHUNK]
      );
      if (rows.length === 0) break;
      const chunk = await this.enqueue({
        type: 'SYSTEM_ANNOUNCEMENT',
        recipientIds: rows.map((row) => row.id),
        title,
        body
      });
      total.inbox += chunk.inbox;
      total.push += chunk.push;
      after = rows[rows.length - 1].id;
    }
    void this.dispatcher.drain();
    return total;
  }

  private async enqueueAll(inputs: EnqueueInput[]): Promise<void> {
    for (const input of inputs) await this.enqueue(input);
    if (inputs.length > 0) void this.dispatcher.drain();
  }

  private async insertChunk(input: EnqueueInput, userIds: string[]): Promise<{ inbox: number; push: number }> {
    const expiresAt = new Date(Date.now() + ttlMsOf(input.type));
    // id sinh ở đây để INSERT mảng xong là biết ngay id, không phải đọc lại.
    const rows = userIds.map((userId) => ({
      id: randomUUID(),
      userId,
      type: input.type,
      title: input.title,
      body: input.body,
      data: input.data ?? {},
      expiresAt
    }));

    try {
      await this.notificationRepo.insert(rows); // một câu INSERT nhiều VALUES — KHÔNG phải save(mảng)
    } catch (error) {
      this.logger.error(`Ghi hộp thư thất bại (${rows.length} người nhận, loại ${input.type})`, error);
      return { inbox: 0, push: 0 };
    }

    try {
      const created = await this.ds.query<{ id: string }[]>(DELIVERY_SQL, [rows.map((r) => r.id), [...MANDATORY_TYPES]]);
      return { inbox: rows.length, push: created.length };
    } catch (error) {
      // Xuống cấp lành: mất tiếng chuông, không mất thông tin — người dùng vẫn thấy tin trong hộp thư.
      this.logger.error('Xếp hàng gửi thất bại — người dùng vẫn thấy tin trong hộp thư', error);
      return { inbox: rows.length, push: 0 };
    }
  }
}
```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd backend && npm run test:integration -- notifications.service`
Expected: PASS, 17 test.

Nếu test "rollback" **fail** (có dòng thông báo): hook đang bắn dù transaction hỏng — kiểm tra `fixture.rollbackThen` thật sự nằm trong `@Transactional()` và `configureTransactionalContext()` đã chạy (integration-module gọi nó).

- [ ] **Step 6: Chạy lại cả bộ tích hợp có sẵn để chắc không hồi quy**

Run: `cd backend && npm run test:integration`
Expected: toàn bộ PASS (dispatcher "câm" mặc định giữ các test cũ không bị ảnh hưởng).

- [ ] **Step 7: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/notifications.service.ts backend/src/modules/notifications/notifications.service.integration.spec.ts backend/src/test-support/integration-module.ts
git commit -m "feat(notifications): notifyAfterCommit, enqueue theo mẻ và broadcast"
```

---

### Task 7: Module, đăng ký vào ứng dụng, lưới `unhandledRejection`

**Files:**
- Create: `backend/src/modules/notifications/notifications.module.ts`
- Modify: `backend/src/app.module.ts`
- Modify: `backend/src/main.ts`

**Interfaces:**
- Consumes: mọi service/entity từ Task 4–6.
- Produces: `NotificationsModule` (export `NotificationsService`) — các module nghiệp vụ ở Task 12 import nó.

- [ ] **Step 1: Tạo module (chỉ có service; controller thêm ở các task sau)**

Tạo `backend/src/modules/notifications/notifications.module.ts`:

```ts
import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { CHANNEL_ADAPTERS } from './channels/channel-adapter.interface';
import { PushAdapter } from './channels/push.adapter';
import { DeviceTokenEntity } from './entities/device-token.entity';
import { NotificationChannelEntity } from './entities/notification-channel.entity';
import { NotificationDeliveryEntity } from './entities/notification-delivery.entity';
import { NotificationPreferenceEntity } from './entities/notification-preference.entity';
import { NotificationEntity } from './entities/notification.entity';
import { NotificationDispatcherService } from './notification-dispatcher.service';
import { NotificationsService } from './notifications.service';

/**
 * Cổng thông báo (spec 2026-10-23-cong-thong-bao-design). Chạy TRONG tiến trình API, chưa tách service.
 * Module này không import module nghiệp vụ nào — ngược lại, groups/expenses/settlements/friendships
 * import nó — nên không có vòng phụ thuộc.
 */
@Module({
  imports: [
    TypeOrmModule.forFeature([
      NotificationChannelEntity,
      DeviceTokenEntity,
      NotificationPreferenceEntity,
      NotificationEntity,
      NotificationDeliveryEntity
    ])
  ],
  controllers: [],
  providers: [
    NotificationsService,
    NotificationDispatcherService,
    PushAdapter,
    // Danh sách adapter đăng ký trong mã. Thêm kênh mới = thêm một adapter vào mảng này.
    { provide: CHANNEL_ADAPTERS, useFactory: (push: PushAdapter) => [push], inject: [PushAdapter] }
  ],
  exports: [NotificationsService]
})
export class NotificationsModule {}
```

- [ ] **Step 2: Đăng ký vào `AppModule`**

Trong `backend/src/app.module.ts`, thêm import:

```ts
import { ScheduleModule } from '@nestjs/schedule';
import { NotificationsModule } from './modules/notifications/notifications.module';
```

và thêm vào mảng `imports`, sau `PaymentsModule`:

```ts
    PaymentsModule,
    ScheduleModule.forRoot(),
    NotificationsModule
```

(giữ nguyên dòng chú thích `// >>> Các module nghiệp vụ được thêm vào đây <<<` ngay sau.)

- [ ] **Step 3: Lưới cuối trong `main.ts`**

Trong `backend/src/main.ts`, thêm **ngay sau** dòng `app.useLogger(appLogger);`:

```ts

  // Lưới cuối của cổng thông báo (spec Mục 7.3): một promise bị bỏ quên không được phép giết tiến trình API.
  // Không thay thế bốn lớp chặn trong NotificationsService/Dispatcher — chỉ biến "sập" thành "một dòng log".
  // Lưu ý: handler này áp cho MỌI unhandledRejection của tiến trình, không riêng thông báo.
  process.on('unhandledRejection', (reason: unknown) => {
    appLogger.error(
      `Unhandled rejection: ${reason instanceof Error ? reason.message : String(reason)}`,
      reason instanceof Error ? reason.stack : undefined,
      'Process'
    );
  });
```

- [ ] **Step 4: Kiểm tra biên dịch và ứng dụng khởi động được KHI THIẾU Firebase**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npm run build`
Expected: không lỗi.

Run: `cd backend && npx jest src/modules/notifications`
Expected: toàn bộ test đơn vị của module PASS (Task 3, 4).

- [ ] **Step 5: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/notifications.module.ts backend/src/app.module.ts backend/src/main.ts
git commit -m "feat(notifications): NotificationsModule, ScheduleModule và lưới unhandledRejection"
```

---

### Task 8: Hộp thư in-app

**Files:**
- Create: `backend/src/modules/notifications/dto/notification.dto.ts`
- Create: `backend/src/modules/notifications/notification-inbox.service.ts`
- Create: `backend/src/modules/notifications/notifications.controller.ts`
- Modify: `backend/src/modules/notifications/notifications.module.ts`
- Test: `backend/src/modules/notifications/notification-inbox.integration.spec.ts`

**Interfaces:**
- Consumes: `NotificationEntity` (Task 4); `encodeSpentAtCursor`/`decodeSpentAtCursor` (có sẵn, `src/common/pagination/spent-at-cursor`).
- Produces:
  - `NotificationResponseDto { id; type; title; body; data; readAt: string | null; createdAt: string }`
  - `NotificationInboxService.list(userId, limit, cursor?) → { items, nextCursor }`, `.unreadCount(userId) → number`, `.markRead(userId, id) → void`, `.markAllRead(userId) → number`
  - Route: `GET /notifications`, `GET /notifications/unread-count`, `POST /notifications/read-all`, `POST /notifications/:id/read`

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notification-inbox.integration.spec.ts`:

```ts
import { NotFoundException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { NotificationInboxService } from './notification-inbox.service';

describe('NotificationInboxService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let inbox: NotificationInboxService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [NotificationInboxService] });
    ds = moduleRef.get(DataSource);
    inbox = moduleRef.get(NotificationInboxService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  /** n thông báo, cách nhau 1 giây, cái i có tiêu đề `tin-i` (i càng lớn càng mới). */
  async function seedInbox(userId: string, n: number): Promise<string[]> {
    const base = Date.now() - n * 1000;
    const ids: string[] = [];
    for (let i = 0; i < n; i++) {
      const [row] = await ds.query<{ id: string }[]>(
        `INSERT INTO notifications (user_id, type, title, body, expires_at, created_at)
         VALUES ($1, 'EXPENSE_CREATED', $2, 'b', now() + interval '1 hour', $3) RETURNING id`,
        [userId, `tin-${i}`, new Date(base + i * 1000)]
      );
      ids.push(row.id);
    }
    return ids;
  }

  it('phân trang theo con trỏ: không trùng, không sót, mới nhất trước', async () => {
    const userId = await seedUser(ds);
    await seedInbox(userId, 5);

    const page1 = await inbox.list(userId, 2);
    const page2 = await inbox.list(userId, 2, page1.nextCursor);
    const page3 = await inbox.list(userId, 2, page2.nextCursor);

    expect([...page1.items, ...page2.items, ...page3.items].map((n) => n.title)).toEqual([
      'tin-4',
      'tin-3',
      'tin-2',
      'tin-1',
      'tin-0'
    ]);
    expect(page1.nextCursor).not.toBeNull();
    expect(page3.nextCursor).toBeNull();
  });

  it('chỉ thấy thông báo của chính mình', async () => {
    const [a, b] = [await seedUser(ds), await seedUser(ds)];
    await seedInbox(a, 2);

    expect((await inbox.list(b, 10)).items).toHaveLength(0);
  });

  it('trả đủ trường cho client: readAt null khi chưa đọc, data là object', async () => {
    const userId = await seedUser(ds);
    await seedInbox(userId, 1);

    const [item] = (await inbox.list(userId, 10)).items;

    expect(item).toMatchObject({ type: 'EXPENSE_CREATED', body: 'b', readAt: null, data: {} });
    expect(typeof item.createdAt).toBe('string');
  });

  it('unread-count chỉ đếm chưa đọc', async () => {
    const userId = await seedUser(ds);
    const ids = await seedInbox(userId, 3);
    await inbox.markRead(userId, ids[0]);

    expect(await inbox.unreadCount(userId)).toBe(2);
  });

  it('markRead đặt read_at; bấm lại không đổi mốc đã đặt (idempotent)', async () => {
    const userId = await seedUser(ds);
    const [id] = await seedInbox(userId, 1);

    await inbox.markRead(userId, id);
    const [first] = await ds.query<{ read_at: Date }[]>(`SELECT read_at FROM notifications WHERE id = $1`, [id]);
    await inbox.markRead(userId, id);
    const [second] = await ds.query<{ read_at: Date }[]>(`SELECT read_at FROM notifications WHERE id = $1`, [id]);

    expect(first.read_at).toBeInstanceOf(Date);
    expect(second.read_at.getTime()).toBe(first.read_at.getTime());
  });

  it('markRead thông báo của người khác → 404 (không lộ là có tồn tại)', async () => {
    const [owner, other] = [await seedUser(ds), await seedUser(ds)];
    const [id] = await seedInbox(owner, 1);

    await expect(inbox.markRead(other, id)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('markAllRead đánh dấu mọi dòng chưa đọc của mình và trả số dòng đổi; không đụng người khác', async () => {
    const [a, b] = [await seedUser(ds), await seedUser(ds)];
    await seedInbox(a, 3);
    await seedInbox(b, 2);

    expect(await inbox.markAllRead(a)).toBe(3);
    expect(await inbox.unreadCount(a)).toBe(0);
    expect(await inbox.unreadCount(b)).toBe(2);
    expect(await inbox.markAllRead(a)).toBe(0);
  });
});
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npm run test:integration -- notification-inbox`
Expected: FAIL — `Cannot find module './notification-inbox.service'`.

- [ ] **Step 3: DTO phản hồi**

Tạo `backend/src/modules/notifications/dto/notification.dto.ts`:

```ts
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class NotificationResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ example: 'EXPENSE_CREATED' })
  type: string;

  @ApiProperty()
  title: string;

  @ApiProperty()
  body: string;

  @ApiProperty({ description: 'Tham số deep link: groupId, settlementId, expenseId…', type: 'object', additionalProperties: { type: 'string' } })
  data: Record<string, string>;

  @ApiProperty({ nullable: true, description: 'null = chưa đọc' })
  readAt: string | null;

  @ApiProperty()
  createdAt: string;
}

export class NotificationListResponseDto {
  @ApiProperty({ type: [NotificationResponseDto] })
  items: NotificationResponseDto[];

  @ApiPropertyOptional({ nullable: true })
  nextCursor: string | null;
}
```

- [ ] **Step 4: Service hộp thư**

Tạo `backend/src/modules/notifications/notification-inbox.service.ts`:

```ts
import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, IsNull, Repository } from 'typeorm';
// Cursor (thời điểm, id) dùng chung với danh sách khoản chi. Tên "SpentAt" là của chỗ dùng đầu tiên;
// với hộp thư, thời điểm đó là `createdAt`.
import { decodeSpentAtCursor as decodeCursor, encodeSpentAtCursor as encodeCursor } from 'src/common/pagination/spent-at-cursor';
import { NotificationResponseDto } from './dto/notification.dto';
import { NotificationEntity } from './entities/notification.entity';

const toDto = (n: NotificationEntity): NotificationResponseDto => ({
  id: n.id,
  type: n.type,
  title: n.title,
  body: n.body,
  data: n.data,
  readAt: n.readAt ? n.readAt.toISOString() : null,
  createdAt: n.createdAt.toISOString()
});

@Injectable()
export class NotificationInboxService {
  constructor(@InjectRepository(NotificationEntity) private readonly repo: Repository<NotificationEntity>) {}

  /** Mới nhất trước. Con trỏ theo (createdAt, id) — `created_at` là timestamptz(3) nên cursor đi qua Date không sót dòng. */
  async list(
    userId: string,
    limit: number,
    cursorRaw?: string
  ): Promise<{ items: NotificationResponseDto[]; nextCursor: string | null }> {
    // Tên thuộc tính (createdAt), không phải tên cột — cùng lý do với ExpensesService.listExpenses.
    const qb = this.repo
      .createQueryBuilder('n')
      .where('n.userId = :userId', { userId })
      .orderBy('n.createdAt', 'DESC')
      .addOrderBy('n.id', 'DESC')
      .take(limit + 1);

    if (cursorRaw) {
      const cursor = decodeCursor(cursorRaw);
      qb.andWhere(
        new Brackets((b) =>
          b
            .where('n.createdAt < :at', { at: cursor.spentAt })
            .orWhere('n.createdAt = :at AND n.id < :id', { at: cursor.spentAt, id: cursor.id })
        )
      );
    }

    const rows = await qb.getMany();
    const page = rows.slice(0, limit);
    const last = page[page.length - 1];
    return {
      items: page.map(toDto),
      nextCursor: rows.length > limit ? encodeCursor(last.createdAt, last.id) : null
    };
  }

  // ponytail: đếm quét các dòng của một người qua IDX_notifications_user_created. Hộp thư của một người
  // không lớn; khi nào chậm thì thêm index một phần WHERE read_at IS NULL.
  unreadCount(userId: string): Promise<number> {
    return this.repo.count({ where: { userId, readAt: IsNull() } });
  }

  async markRead(userId: string, id: string): Promise<void> {
    // 404 cho cả "không tồn tại" lẫn "của người khác" — không lộ sự tồn tại của thông báo người khác.
    if (!(await this.repo.exists({ where: { id, userId } }))) {
      throw new NotFoundException('Không tìm thấy thông báo');
    }
    await this.repo.update({ id, userId, readAt: IsNull() }, { readAt: new Date() });
  }

  async markAllRead(userId: string): Promise<number> {
    const result = await this.repo.update({ userId, readAt: IsNull() }, { readAt: new Date() });
    return result.affected ?? 0;
  }
}
```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd backend && npm run test:integration -- notification-inbox`
Expected: PASS, 7 test.

- [ ] **Step 6: Controller và nối vào module**

Tạo `backend/src/modules/notifications/notifications.controller.ts`:

```ts
import { Controller, Get, HttpCode, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { NotificationListResponseDto } from './dto/notification.dto';
import { NotificationInboxService } from './notification-inbox.service';

/**
 * Chỉ đánh dấu đã đọc khi người dùng CHỦ ĐỘNG bấm (vào một thông báo, hoặc nút "đánh dấu tất cả").
 * Mở màn hộp thư không tính — như GitHub/Plane/Gmail: huy hiệu là danh sách việc chưa xử lý.
 */
@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly inbox: NotificationInboxService) {}

  @Get()
  @SwaggerDoc({ summary: 'Hộp thư thông báo, mới nhất trước', responseType: NotificationListResponseDto })
  list(@CurrentUser() user: UserEntity, @Query() query: CursorPaginationQueryDto) {
    return this.inbox.list(user.id, query.limit ?? 20, query.cursor);
  }

  @Get('unread-count')
  @SwaggerDoc({ summary: 'Số thông báo chưa đọc — cho huy hiệu trên chuông' })
  async unreadCount(@CurrentUser() user: UserEntity) {
    return { count: await this.inbox.unreadCount(user.id) };
  }

  @Post('read-all')
  @HttpCode(200)
  @SwaggerDoc({ summary: 'Đánh dấu tất cả đã đọc' })
  async readAll(@CurrentUser() user: UserEntity) {
    return { updated: await this.inbox.markAllRead(user.id) };
  }

  @Post(':id/read')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Đánh dấu một thông báo đã đọc', params: [{ name: 'id', type: String }] })
  async markRead(@CurrentUser() user: UserEntity, @Param('id') id: string): Promise<void> {
    await this.inbox.markRead(user.id, id);
  }
}
```

Trong `notifications.module.ts`: thêm import `NotificationsController` và `NotificationInboxService`, đổi `controllers: []` thành `controllers: [NotificationsController]`, và thêm `NotificationInboxService` vào `providers`.

- [ ] **Step 7: Kiểm tra biên dịch**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json`
Expected: không lỗi.

- [ ] **Step 8: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/dto backend/src/modules/notifications/notification-inbox.service.ts backend/src/modules/notifications/notification-inbox.integration.spec.ts backend/src/modules/notifications/notifications.controller.ts backend/src/modules/notifications/notifications.module.ts
git commit -m "feat(notifications): hộp thư in-app — danh sách phân trang, đếm chưa đọc, đánh dấu đã đọc"
```

---

### Task 9: Danh mục kênh (phía admin)

**Files:**
- Create: `backend/src/modules/notifications/dto/notification-channel.dto.ts`
- Create: `backend/src/modules/notifications/notification-channels.service.ts`
- Test: `backend/src/modules/notifications/notification-channels.service.spec.ts`

**Interfaces:**
- Consumes: `CHANNEL_ADAPTERS`, `ChannelAdapter` (Task 4); `NotificationErrorCode` (Task 3); `NotificationChannelEntity` (Task 4).
- Produces:
  - `CreateNotificationChannelDto { key; label; enabled?; sortOrder? }`, `UpdateNotificationChannelDto { label?; enabled?; sortOrder? }`, `NotificationChannelResponseDto`
  - `NotificationChannelsService.listEnabled(): Promise<NotificationChannelEntity[]>`, `.listAll()`, `.create(dto)`, `.update(id, dto)`

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notification-channels.service.spec.ts`:

```ts
import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { ChannelAdapter } from './channels/channel-adapter.interface';
import { NotificationChannelEntity } from './entities/notification-channel.entity';
import { NotificationChannelsService } from './notification-channels.service';

const channel = (over: Partial<NotificationChannelEntity> = {}): NotificationChannelEntity =>
  Object.assign(new NotificationChannelEntity(), {
    id: 'chan-1',
    key: 'PUSH',
    label: 'Thông báo đẩy',
    enabled: true,
    sortOrder: 1,
    ...over
  });

const adapterFor = (key: string): ChannelAdapter => ({ key, isReady: () => true, send: jest.fn() });

describe('NotificationChannelsService', () => {
  let service: NotificationChannelsService;
  let repo: jest.Mocked<Repository<NotificationChannelEntity>>;

  beforeEach(() => {
    repo = {
      find: jest.fn(),
      findOne: jest.fn(),
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn((e: Partial<NotificationChannelEntity>) => Object.assign(new NotificationChannelEntity(), e)),
      save: jest.fn((e) => Promise.resolve(e as NotificationChannelEntity))
    } as unknown as jest.Mocked<Repository<NotificationChannelEntity>>;
    // Có adapter cho PUSH và EMAIL; không có cho ZALO.
    service = new NotificationChannelsService(repo, [adapterFor('PUSH'), adapterFor('EMAIL')]);
  });

  it('listEnabled chỉ lấy kênh đang bật, theo sort_order', async () => {
    repo.find.mockResolvedValue([channel()]);

    await service.listEnabled();

    expect(repo.find).toHaveBeenCalledWith({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  });

  it('listAll lấy cả kênh đang tắt để bật lại được', async () => {
    await service.listAll();

    expect(repo.find).toHaveBeenCalledWith({ order: { sortOrder: 'ASC' } });
  });

  it('QĐ-10: key không có adapter trong mã → 400 NOTIFICATION_CHANNEL_NO_ADAPTER, không ghi gì', async () => {
    await expect(service.create({ key: 'ZALO', label: 'Zalo' })).rejects.toMatchObject({
      errorCode: 'NOTIFICATION_CHANNEL_NO_ADAPTER'
    });
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('key đã tồn tại → 409 NOTIFICATION_CHANNEL_KEY_EXISTS', async () => {
    repo.count.mockResolvedValue(1);

    await expect(service.create({ key: 'EMAIL', label: 'Email' })).rejects.toMatchObject({
      errorCode: 'NOTIFICATION_CHANNEL_KEY_EXISTS',
      status: 409
    });
  });

  it('tạo kênh có adapter: mặc định bật và sort_order 0', async () => {
    await service.create({ key: 'EMAIL', label: 'Email' });

    expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ key: 'EMAIL', label: 'Email', enabled: true, sortOrder: 0 }));
  });

  it('update chỉ đổi các trường được gửi, KHÔNG đổi key', async () => {
    const existing = channel();
    repo.findOne.mockResolvedValue(existing);

    await service.update('chan-1', { enabled: false });

    expect(repo.save).toHaveBeenCalledWith(expect.objectContaining({ key: 'PUSH', label: 'Thông báo đẩy', enabled: false }));
  });

  it('update kênh không tồn tại → 404', async () => {
    repo.findOne.mockResolvedValue(null);

    await expect(service.update('nope', { enabled: false })).rejects.toBeInstanceOf(NotFoundException);
  });
});
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/notifications/notification-channels`
Expected: FAIL — `Cannot find module './notification-channels.service'`.

- [ ] **Step 3: DTO**

Tạo `backend/src/modules/notifications/dto/notification-channel.dto.ts`:

```ts
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsInt, IsOptional, IsString, Length, Matches, Min } from 'class-validator';

export class CreateNotificationChannelDto {
  @ApiProperty({ example: 'EMAIL', description: 'Phải khớp một adapter đã đăng ký trong mã nguồn' })
  @IsString()
  @Matches(/^[A-Z][A-Z0-9_]{1,29}$/, { message: 'key chỉ gồm chữ HOA, số, gạch dưới; 2-30 ký tự' })
  key: string;

  @ApiProperty({ example: 'Email' })
  @IsString()
  @Length(1, 100)
  label: string;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional({ default: 0 })
  @IsOptional()
  @IsInt()
  @Min(0)
  sortOrder?: number;
}

/** `key` không đổi được sau khi tạo — nó là khoá ngoại của delivery và cài đặt. */
export class UpdateNotificationChannelDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 100)
  label?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(0)
  sortOrder?: number;
}

export class NotificationChannelResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  key: string;

  @ApiProperty()
  label: string;

  @ApiProperty()
  enabled: boolean;

  @ApiProperty()
  sortOrder: number;
}
```

- [ ] **Step 4: Service**

Tạo `backend/src/modules/notifications/notification-channels.service.ts`:

```ts
import { HttpStatus, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { CHANNEL_ADAPTERS, ChannelAdapter } from './channels/channel-adapter.interface';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import { CreateNotificationChannelDto, UpdateNotificationChannelDto } from './dto/notification-channel.dto';
import { NotificationChannelEntity } from './entities/notification-channel.entity';

@Injectable()
export class NotificationChannelsService {
  constructor(
    @InjectRepository(NotificationChannelEntity) private readonly repo: Repository<NotificationChannelEntity>,
    @Inject(CHANNEL_ADAPTERS) private readonly adapters: ChannelAdapter[]
  ) {}

  /** Cho màn cài đặt của người dùng. */
  listEnabled(): Promise<NotificationChannelEntity[]> {
    return this.repo.find({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  }

  /** Cho màn quản trị — hiện cả kênh đang tắt để bật lại được. */
  listAll(): Promise<NotificationChannelEntity[]> {
    return this.repo.find({ order: { sortOrder: 'ASC' } });
  }

  async create(dto: CreateNotificationChannelDto): Promise<NotificationChannelEntity> {
    // QĐ-10: không hứa suông. Thêm một dòng chỉ có nghĩa khi mã có adapter khớp `key`.
    if (!this.adapters.some((adapter) => adapter.key === dto.key)) {
      throw new BusinessException(
        NotificationErrorCode.CHANNEL_NO_ADAPTER,
        `Chưa có adapter cho kênh ${dto.key} trong mã nguồn nên chưa thể thêm`
      );
    }
    if ((await this.repo.count({ where: { key: dto.key } })) > 0) {
      throw new BusinessException(NotificationErrorCode.CHANNEL_KEY_EXISTS, 'Mã kênh đã tồn tại', HttpStatus.CONFLICT);
    }
    return this.repo.save(
      this.repo.create({ key: dto.key, label: dto.label, enabled: dto.enabled ?? true, sortOrder: dto.sortOrder ?? 0 })
    );
  }

  async update(id: string, dto: UpdateNotificationChannelDto): Promise<NotificationChannelEntity> {
    const channel = await this.repo.findOne({ where: { id } });
    if (!channel) throw new NotFoundException('Không tìm thấy kênh thông báo');
    if (dto.label !== undefined) channel.label = dto.label;
    if (dto.enabled !== undefined) channel.enabled = dto.enabled;
    if (dto.sortOrder !== undefined) channel.sortOrder = dto.sortOrder;
    return this.repo.save(channel);
  }
}
```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/notifications/notification-channels`
Expected: PASS, 7 test.

- [ ] **Step 6: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/dto/notification-channel.dto.ts backend/src/modules/notifications/notification-channels.service.ts backend/src/modules/notifications/notification-channels.service.spec.ts
git commit -m "feat(notifications): quản lý danh mục kênh, từ chối kênh chưa có adapter"
```

---

### Task 10: Cài đặt theo người dùng và token thiết bị

**Files:**
- Modify: `backend/src/modules/notifications/dto/notification.dto.ts`
- Create: `backend/src/modules/notifications/notification-settings.service.ts`
- Create: `backend/src/modules/notifications/notification-settings.controller.ts`
- Modify: `backend/src/modules/notifications/notifications.module.ts`
- Test: `backend/src/modules/notifications/notification-settings.integration.spec.ts`

**Interfaces:**
- Consumes: `NotificationChannelsService.listEnabled()` (Task 9); `NOTIFICATION_TYPE_KEYS`, `isMandatory` (Task 3); `NotificationErrorCode` (Task 3).
- Produces:
  - `NotificationSettingsService.getSettings(userId) → { channels: { key; label }[]; items: { channelKey; type; enabled; mandatory }[] }`
  - `NotificationSettingsService.updateSettings(userId, { items: { channelKey; type; enabled }[] }): Promise<void>`
  - `NotificationSettingsService.registerToken(userId, { token; platform }): Promise<void>`, `.unregisterToken(userId, token): Promise<void>`
  - Route: `GET /notification-settings`, `PUT /notification-settings`, `POST /device-tokens`, `DELETE /device-tokens/:token`

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `backend/src/modules/notifications/notification-settings.integration.spec.ts`:

```ts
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
      providers: [
        NotificationSettingsService,
        NotificationChannelsService,
        { provide: CHANNEL_ADAPTERS, useValue: [] }
      ]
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

      await settings.updateSettings(userId, { items: [{ channelKey: 'PUSH', type: 'EXPENSE_CREATED', enabled: false }] });
      expect(await itemOf(userId, 'PUSH', 'EXPENSE_CREATED')).toMatchObject({ enabled: false });

      await settings.updateSettings(userId, { items: [{ channelKey: 'PUSH', type: 'EXPENSE_CREATED', enabled: true }] });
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

    it('ghi nhiều dòng bằng MỘT câu lệnh (QĐ-16)', async () => {
      const userId = await seedUser(ds);
      const rows = await ds.query(`SELECT count(*) FROM notification_preferences WHERE user_id = $1`, [userId]);
      expect(rows[0].count).toBe('0');

      await settings.updateSettings(userId, {
        items: ['FRIEND_REQUEST', 'GROUP_MEMBER_ADDED', 'EXPENSE_CREATED'].map((type) => ({
          channelKey: 'PUSH',
          type: type as never,
          enabled: false
        }))
      });

      const after = await ds.query(`SELECT count(*) FROM notification_preferences WHERE user_id = $1`, [userId]);
      expect(after[0].count).toBe('3');
    });
  });

  describe('device token', () => {
    const tokensOf = (userId: string) =>
      ds.query<{ token: string; platform: string }[]>(`SELECT token, platform FROM device_tokens WHERE user_id = $1`, [userId]);

    it('đăng ký token mới', async () => {
      const userId = await seedUser(ds);

      await settings.registerToken(userId, { token: `tok-${userId}`, platform: 'android' });

      expect(await tokensOf(userId)).toEqual([{ token: `tok-${userId}`, platform: 'android' }]);
    });

    it('đăng ký lại cùng token từ tài khoản khác → quyền sở hữu chuyển cho người đăng nhập gần nhất', async () => {
      const [a, b] = [await seedUser(ds), await seedUser(ds)];
      const token = `shared-${a}`;

      await settings.registerToken(a, { token, platform: 'android' });
      await settings.registerToken(b, { token, platform: 'android' });

      expect(await tokensOf(a)).toHaveLength(0);
      expect(await tokensOf(b)).toHaveLength(1);
    });

    it('đăng ký lại cùng token của chính mình không sinh dòng thứ hai', async () => {
      const userId = await seedUser(ds);
      const token = `again-${userId}`;

      await settings.registerToken(userId, { token, platform: 'android' });
      await settings.registerToken(userId, { token, platform: 'android' });

      expect(await tokensOf(userId)).toHaveLength(1);
    });

    it('huỷ đăng ký xoá token của mình', async () => {
      const userId = await seedUser(ds);
      await settings.registerToken(userId, { token: `del-${userId}`, platform: 'ios' });

      await settings.unregisterToken(userId, `del-${userId}`);

      expect(await tokensOf(userId)).toHaveLength(0);
    });

    it('KHÔNG xoá được token đang thuộc người khác', async () => {
      const [owner, other] = [await seedUser(ds), await seedUser(ds)];
      await settings.registerToken(owner, { token: `own-${owner}`, platform: 'android' });

      await settings.unregisterToken(other, `own-${owner}`);

      expect(await tokensOf(owner)).toHaveLength(1);
    });
  });
});
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npm run test:integration -- notification-settings`
Expected: FAIL — `Cannot find module './notification-settings.service'`.

- [ ] **Step 3: Thêm DTO**

Thêm vào cuối `backend/src/modules/notifications/dto/notification.dto.ts` (và bổ sung các import ở đầu file: `import { Type } from 'class-transformer';`, `import { ArrayMaxSize, IsArray, IsBoolean, IsIn, IsString, Length, MaxLength, MinLength, ValidateNested } from 'class-validator';`, `import { NOTIFICATION_TYPE_KEYS, NotificationType } from '../constants/notification-type.constant';`):

```ts
export class NotificationPreferenceItemDto {
  @ApiProperty({ example: 'PUSH' })
  @IsString()
  channelKey: string;

  @ApiProperty({ enum: NOTIFICATION_TYPE_KEYS })
  @IsIn(NOTIFICATION_TYPE_KEYS)
  type: NotificationType;

  @ApiProperty()
  @IsBoolean()
  enabled: boolean;
}

export class UpdateNotificationSettingsDto {
  @ApiProperty({ type: [NotificationPreferenceItemDto] })
  @IsArray()
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => NotificationPreferenceItemDto)
  items: NotificationPreferenceItemDto[];
}

export class NotificationSettingsItemDto extends NotificationPreferenceItemDto {
  @ApiProperty({ description: 'true = không tắt được (DEBT_REMINDER); màn hình hiện công tắc bật và khoá' })
  mandatory: boolean;
}

export class NotificationSettingsResponseDto {
  @ApiProperty({ type: 'array', items: { type: 'object', properties: { key: { type: 'string' }, label: { type: 'string' } } } })
  channels: { key: string; label: string }[];

  @ApiProperty({ type: [NotificationSettingsItemDto] })
  items: NotificationSettingsItemDto[];
}

export class RegisterDeviceTokenDto {
  @ApiProperty({ description: 'Token FCM của thiết bị' })
  @IsString()
  @MinLength(20)
  @MaxLength(1024)
  token: string;

  @ApiProperty({ enum: ['android', 'ios', 'web'] })
  @IsIn(['android', 'ios', 'web'])
  platform: 'android' | 'ios' | 'web';
}

export class BroadcastNotificationDto {
  @ApiProperty({ example: 'Bảo trì hệ thống' })
  @IsString()
  @Length(1, 200)
  title: string;

  @ApiProperty({ example: 'Hệ thống sẽ bảo trì lúc 2h sáng ngày mai.' })
  @IsString()
  @Length(1, 2000)
  body: string;
}
```

(Dòng `import { ... } from 'class-validator'` chỉ cần các tên chưa có; `Length` cũng dùng ở Task 11 nên khai luôn ở đây.)

- [ ] **Step 4: Service**

Tạo `backend/src/modules/notifications/notification-settings.service.ts`:

```ts
import { Injectable } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { NOTIFICATION_TYPE_KEYS, isMandatory } from './constants/notification-type.constant';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import {
  NotificationSettingsResponseDto,
  RegisterDeviceTokenDto,
  UpdateNotificationSettingsDto
} from './dto/notification.dto';
import { NotificationPreferenceEntity } from './entities/notification-preference.entity';
import { NotificationChannelsService } from './notification-channels.service';

@Injectable()
export class NotificationSettingsService {
  constructor(
    @InjectRepository(NotificationPreferenceEntity) private readonly prefRepo: Repository<NotificationPreferenceEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly channels: NotificationChannelsService
  ) {}

  /**
   * Ma trận (kênh đang bật × loại). KHÔNG CÓ DÒNG nghĩa là mặc định (bật), nên người dùng mới có 0 dòng
   * trong DB mà vẫn thấy đủ công tắc. Loại bắt buộc luôn hiện enabled + mandatory.
   */
  async getSettings(userId: string): Promise<NotificationSettingsResponseDto> {
    const [channels, prefs] = await Promise.all([this.channels.listEnabled(), this.prefRepo.find({ where: { userId } })]);
    const stored = new Map(prefs.map((p) => [`${p.channelKey}:${p.type}`, p.enabled]));

    return {
      channels: channels.map((c) => ({ key: c.key, label: c.label })),
      items: channels.flatMap((c) =>
        NOTIFICATION_TYPE_KEYS.map((type) => ({
          channelKey: c.key,
          type,
          mandatory: isMandatory(type),
          enabled: isMandatory(type) || (stored.get(`${c.key}:${type}`) ?? true)
        }))
      )
    };
  }

  async updateSettings(userId: string, dto: UpdateNotificationSettingsDto): Promise<void> {
    // Cùng cặp (kênh, loại) hai lần trong một yêu cầu → bản cuối thắng. Không dedupe thì Postgres từ chối
    // "ON CONFLICT DO UPDATE command cannot affect row a second time".
    const unique = new Map(dto.items.map((item) => [`${item.channelKey}:${item.type}`, item]));
    const items = [...unique.values()];

    const enabledChannels = new Set((await this.channels.listEnabled()).map((c) => c.key));
    // Kiểm TOÀN BỘ trước khi ghi: một dòng sai thì không dòng hợp lệ nào đi cùng được lọt vào.
    for (const item of items) {
      if (!enabledChannels.has(item.channelKey)) {
        throw new BusinessException(
          NotificationErrorCode.CHANNEL_NOT_FOUND,
          `Kênh ${item.channelKey} không tồn tại hoặc đang tắt`
        );
      }
      if (!item.enabled && isMandatory(item.type)) {
        throw new BusinessException(
          NotificationErrorCode.TYPE_MANDATORY,
          `Loại thông báo ${item.type} là bắt buộc, không thể tắt`
        );
      }
    }
    if (items.length === 0) return;

    // Một câu lệnh cho cả mẻ (QĐ-16).
    await this.ds.query(
      `INSERT INTO notification_preferences (user_id, channel_key, type, enabled)
       SELECT $1::uuid, v.channel_key, v.type, v.enabled
       FROM unnest($2::text[], $3::text[], $4::boolean[]) AS v(channel_key, type, enabled)
       ON CONFLICT (user_id, channel_key, type) DO UPDATE SET enabled = EXCLUDED.enabled`,
      [userId, items.map((i) => i.channelKey), items.map((i) => i.type), items.map((i) => i.enabled)]
    );
  }

  /** Upsert theo `token`: quyền sở hữu chuyển về người đăng nhập gần nhất (xem ghi chú ở migration device_tokens). */
  async registerToken(userId: string, dto: RegisterDeviceTokenDto): Promise<void> {
    await this.ds.query(
      `INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, $3)
       ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, last_seen_at = now()`,
      [userId, dto.token, dto.platform]
    );
  }

  /** Chỉ xoá token của chính mình: token đã chuyển sang người khác thì lệnh đăng xuất cũ không được xoá của họ. */
  async unregisterToken(userId: string, token: string): Promise<void> {
    await this.ds.query(`DELETE FROM device_tokens WHERE token = $1 AND user_id = $2`, [token, userId]);
  }
}
```

- [ ] **Step 5: Chạy lại, xác nhận qua**

Run: `cd backend && npm run test:integration -- notification-settings`
Expected: PASS, 11 test.

- [ ] **Step 6: Controller và nối vào module**

Tạo `backend/src/modules/notifications/notification-settings.controller.ts`:

```ts
import { Body, Controller, Delete, Get, HttpCode, Param, Post, Put, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  NotificationSettingsResponseDto,
  RegisterDeviceTokenDto,
  UpdateNotificationSettingsDto
} from './dto/notification.dto';
import { NotificationSettingsService } from './notification-settings.service';

@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class NotificationSettingsController {
  constructor(private readonly settings: NotificationSettingsService) {}

  @Get('notification-settings')
  @SwaggerDoc({
    summary: 'Ma trận bật/tắt thông báo theo (kênh, loại); `mandatory` = không tắt được',
    responseType: NotificationSettingsResponseDto
  })
  get(@CurrentUser() user: UserEntity) {
    return this.settings.getSettings(user.id);
  }

  @Put('notification-settings')
  @HttpCode(204)
  @SwaggerDoc({
    summary: 'Cập nhật bật/tắt. Tắt loại bắt buộc → 400 NOTIFICATION_TYPE_MANDATORY',
    bodyType: UpdateNotificationSettingsDto
  })
  async update(@CurrentUser() user: UserEntity, @Body() dto: UpdateNotificationSettingsDto): Promise<void> {
    await this.settings.updateSettings(user.id, dto);
  }

  @Post('device-tokens')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Đăng ký token FCM của thiết bị (upsert theo token)', bodyType: RegisterDeviceTokenDto })
  async register(@CurrentUser() user: UserEntity, @Body() dto: RegisterDeviceTokenDto): Promise<void> {
    await this.settings.registerToken(user.id, dto);
  }

  // `token` nằm trong NON_UUID_PARAM_NAMES của UuidParamsGuard nên không bị chặn vì không phải UUID.
  @Delete('device-tokens/:token')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Huỷ đăng ký token — gọi khi đăng xuất', params: [{ name: 'token', type: String }] })
  async unregister(@CurrentUser() user: UserEntity, @Param('token') token: string): Promise<void> {
    await this.settings.unregisterToken(user.id, token);
  }
}
```

Trong `notifications.module.ts`: thêm import `NotificationSettingsController`, `NotificationSettingsService`, `NotificationChannelsService`; `controllers: [NotificationsController, NotificationSettingsController]`; thêm `NotificationSettingsService` và `NotificationChannelsService` vào `providers`.

- [ ] **Step 7: Kiểm tra biên dịch**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json`
Expected: không lỗi.

- [ ] **Step 8: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/dto/notification.dto.ts backend/src/modules/notifications/notification-settings.service.ts backend/src/modules/notifications/notification-settings.controller.ts backend/src/modules/notifications/notification-settings.integration.spec.ts backend/src/modules/notifications/notifications.module.ts
git commit -m "feat(notifications): cài đặt bật/tắt theo người dùng và đăng ký token thiết bị"
```

---

### Task 11: API quản trị — kênh và broadcast

**Files:**
- Create: `backend/src/modules/notifications/admin-notifications.controller.ts`
- Modify: `backend/src/modules/notifications/notifications.module.ts`

**Interfaces:**
- Consumes: `NotificationChannelsService` (Task 9); `NotificationsService.broadcast` (Task 6); `BroadcastNotificationDto` (Task 10); `AdminGuard` (`src/modules/admin/guards/admin.guard`).
- Produces: Route `GET|POST /admin/notification-channels`, `PATCH /admin/notification-channels/:id`, `POST /admin/notifications/broadcast`.

Controller này chỉ nối các service đã có test đầy đủ ở Task 6 và 9 — không có logic mới để viết test.

- [ ] **Step 1: Controller**

Tạo `backend/src/modules/notifications/admin-notifications.controller.ts`:

```ts
import { Body, Controller, Get, HttpCode, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  CreateNotificationChannelDto,
  NotificationChannelResponseDto,
  UpdateNotificationChannelDto
} from './dto/notification-channel.dto';
import { BroadcastNotificationDto } from './dto/notification.dto';
import { NotificationChannelsService } from './notification-channels.service';
import { NotificationsService } from './notifications.service';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin')
export class AdminNotificationsController {
  constructor(
    private readonly channels: NotificationChannelsService,
    private readonly notifications: NotificationsService
  ) {}

  @Get('notification-channels')
  @SwaggerDoc({
    summary: 'Mọi kênh thông báo kể cả kênh đang tắt (admin)',
    responseType: NotificationChannelResponseDto,
    isArray: true
  })
  listChannels() {
    return this.channels.listAll();
  }

  @Post('notification-channels')
  @SwaggerDoc({
    summary: 'Thêm kênh — key phải có adapter trong mã, nếu không 400 NOTIFICATION_CHANNEL_NO_ADAPTER (admin)',
    bodyType: CreateNotificationChannelDto,
    responseType: NotificationChannelResponseDto,
    status: 201
  })
  createChannel(@Body() dto: CreateNotificationChannelDto) {
    return this.channels.create(dto);
  }

  @Patch('notification-channels/:id')
  @SwaggerDoc({
    summary: 'Đổi nhãn / bật-tắt / thứ tự của kênh — key không đổi được (admin)',
    bodyType: UpdateNotificationChannelDto,
    responseType: NotificationChannelResponseDto,
    params: [{ name: 'id', type: String }]
  })
  updateChannel(@Param('id') id: string, @Body() dto: UpdateNotificationChannelDto) {
    return this.channels.update(id, dto);
  }

  /**
   * 202: phần hộp thư đã ghi xong và con số trả về là SỐ THẬT, nhưng phần push thì mới chỉ xếp hàng —
   * dispatcher gửi sau. Thay khối placeholder "Đẩy thông báo" ở Mục 7.10 spec hệ thống.
   */
  @Post('notifications/broadcast')
  @HttpCode(202)
  @SwaggerDoc({
    summary: 'Gửi thông báo hệ thống tới mọi người dùng đang hoạt động (admin)',
    bodyType: BroadcastNotificationDto
  })
  broadcast(@Body() dto: BroadcastNotificationDto) {
    return this.notifications.broadcast(dto.title, dto.body);
  }
}
```

- [ ] **Step 2: Nối vào module**

Trong `notifications.module.ts`: thêm import `AdminNotificationsController` và `AdminGuard` (`import { AdminGuard } from '../admin/guards/admin.guard';`), thêm controller vào mảng `controllers`, và thêm `AdminGuard` vào `providers` (nó `@Injectable()` không phụ thuộc gì — giống cách `AdminModule` đang khai).

Kết quả cuối cùng của `notifications.module.ts` — soát lại cho khớp:

```ts
  controllers: [NotificationsController, NotificationSettingsController, AdminNotificationsController],
  providers: [
    NotificationsService,
    NotificationDispatcherService,
    NotificationInboxService,
    NotificationSettingsService,
    NotificationChannelsService,
    PushAdapter,
    AdminGuard,
    { provide: CHANNEL_ADAPTERS, useFactory: (push: PushAdapter) => [push], inject: [PushAdapter] }
  ],
  exports: [NotificationsService]
```

- [ ] **Step 3: Kiểm tra biên dịch và khởi tạo module**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npm run build`
Expected: không lỗi.

- [ ] **Step 4: Checkpoint — dừng và báo cáo**

Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/notifications/admin-notifications.controller.ts backend/src/modules/notifications/notifications.module.ts
git commit -m "feat(notifications): API quản trị kênh và broadcast thông báo hệ thống"
```

---

### Task 12: Cắm vào các điểm phát nghiệp vụ

**Files:**
- Create: `backend/src/modules/friendships/providers/notifications-friend-notification-dispatcher.provider.ts`
- Delete: `backend/src/modules/friendships/providers/noop-friend-notification-dispatcher.provider.ts`
- Modify: `backend/src/modules/friendships/friendships.module.ts`
- Modify: `backend/src/modules/expenses/expenses.service.ts`, `expenses.module.ts`
- Modify: `backend/src/modules/settlements/settlements.service.ts`, `settlements.module.ts`, `settlements.service.spec.ts`
- Modify: `backend/src/modules/groups/groups.service.ts`, `groups.module.ts`, `groups.service.spec.ts`
- Test: `backend/src/modules/friendships/providers/notifications-friend-notification-dispatcher.provider.spec.ts`
- Test: `backend/src/modules/expenses/expense-notifications.integration.spec.ts`

**Interfaces:**
- Consumes: `NotificationsService.notifyAfterCommit`, `EnqueueInput` (Task 6); `NotificationsModule` (Task 7); `formatVnd` (Task 3).
- Produces: bốn điểm phát hoạt động — `FRIEND_REQUEST`, `EXPENSE_CREATED` + `EXPENSE_PAID_BY_YOU`, `SETTLEMENT_AWAITING_CONFIRMATION` / `SETTLEMENT_CONFIRMED` / `SETTLEMENT_REJECTED`, `GROUP_MEMBER_ADDED`.

#### 12a — Lời mời kết bạn

`friendships.service.ts` **không sửa**: cài đặt thật của `FriendNotificationDispatcher` gọi `notifyAfterCommit` (đồng bộ, trả `void`) nên `await dispatcher.notify…` resolve ngay — không chờ Google. Hàm này không có `@Transactional()`, và nhánh `catch` của `notifyAfterCommit` chính là thứ cho phép nó chạy an toàn.

- [ ] **Step 1: Viết test (sẽ thất bại)**

Tạo `backend/src/modules/friendships/providers/notifications-friend-notification-dispatcher.provider.spec.ts`:

```ts
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../users/users.service';
import { NotificationsFriendNotificationDispatcher } from './notifications-friend-notification-dispatcher.provider';

describe('NotificationsFriendNotificationDispatcher', () => {
  let notifications: { notifyAfterCommit: jest.Mock };
  let users: { findByIds: jest.Mock };
  let dispatcher: NotificationsFriendNotificationDispatcher;

  beforeEach(() => {
    notifications = { notifyAfterCommit: jest.fn() };
    users = { findByIds: jest.fn().mockResolvedValue([{ id: 'sender', displayName: 'An', avatarUrl: null }]) };
    dispatcher = new NotificationsFriendNotificationDispatcher(
      notifications as unknown as NotificationsService,
      users as unknown as UsersService
    );
  });

  it('trả về ngay, không chờ thông báo — người gửi lời mời không phải ngồi chờ Google', async () => {
    await expect(dispatcher.notifyFriendRequestCreated('sender', 'receiver')).resolves.toBeUndefined();

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(users.findByIds).not.toHaveBeenCalled(); // tra tên nằm TRONG thunk, chưa chạy ở điểm gọi
  });

  it('thunk dựng thông báo FRIEND_REQUEST cho người nhận, nội dung có tên người gửi', async () => {
    await dispatcher.notifyFriendRequestCreated('sender', 'receiver');
    const build = notifications.notifyAfterCommit.mock.calls[0][0] as () => Promise<unknown>;

    expect(await build()).toEqual([
      {
        type: 'FRIEND_REQUEST',
        recipientIds: ['receiver'],
        title: 'Lời mời kết bạn mới',
        body: 'An muốn kết bạn với bạn',
        data: { type: 'FRIEND_REQUEST', senderId: 'sender' }
      }
    ]);
  });

  it('không tra được tên người gửi vẫn dựng được thông báo', async () => {
    users.findByIds.mockResolvedValue([]);
    await dispatcher.notifyFriendRequestCreated('sender', 'receiver');
    const build = notifications.notifyAfterCommit.mock.calls[0][0] as () => Promise<{ body: string }[]>;

    expect((await build())[0].body).toBe('Ai đó muốn kết bạn với bạn');
  });
});
```

- [ ] **Step 2: Chạy, xác nhận thất bại**

Run: `cd backend && npx jest src/modules/friendships/providers`
Expected: FAIL — `Cannot find module './notifications-friend-notification-dispatcher.provider'`.

- [ ] **Step 3: Cài đặt, thay bản no-op**

Tạo `backend/src/modules/friendships/providers/notifications-friend-notification-dispatcher.provider.ts`:

```ts
import { Injectable } from '@nestjs/common';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { UsersService } from '../../users/users.service';
import { FriendNotificationDispatcher } from '../interfaces/friend-notification-dispatcher.interface';

/** Cài đặt thật của `FriendNotificationDispatcher`, thay bản no-op (interface giữ nguyên). */
@Injectable()
export class NotificationsFriendNotificationDispatcher implements FriendNotificationDispatcher {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly usersService: UsersService
  ) {}

  notifyFriendRequestCreated(senderId: string, receiverId: string): Promise<void> {
    // Tra tên nằm TRONG thunk: lỗi tra cứu không được làm hỏng API gửi lời mời.
    this.notifications.notifyAfterCommit(async () => {
      const [sender] = await this.usersService.findByIds([senderId]);
      return [
        {
          type: 'FRIEND_REQUEST',
          recipientIds: [receiverId],
          title: 'Lời mời kết bạn mới',
          body: `${sender?.displayName ?? 'Ai đó'} muốn kết bạn với bạn`,
          data: { type: 'FRIEND_REQUEST', senderId }
        }
      ];
    });
    return Promise.resolve();
  }
}
```

Xoá bản cũ:

```bash
git rm backend/src/modules/friendships/providers/noop-friend-notification-dispatcher.provider.ts
```

(`git rm` chỉ stage việc xoá, chưa commit.)

Sửa `backend/src/modules/friendships/friendships.module.ts`: thay import `NoopFriendNotificationDispatcher` bằng `NotificationsFriendNotificationDispatcher`, thêm `import { NotificationsModule } from '../notifications/notifications.module';`, thêm `NotificationsModule` vào `imports`, và thay dòng provider cùng dòng `TODO(G3-3)` phía trên nó bằng:

```ts
    { provide: FRIEND_NOTIFICATION_DISPATCHER, useClass: NotificationsFriendNotificationDispatcher }
```

- [ ] **Step 4: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/friendships`
Expected: PASS (gồm cả `friendships.service.spec.ts` không đổi vì nó mock interface).

#### 12b — Khoản chi

- [ ] **Step 5: Viết test tích hợp (sẽ thất bại)**

Tạo `backend/src/modules/expenses/expense-notifications.integration.spec.ts`:

```ts
import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { createIntegrationModule, eventually, seedGroup } from 'src/test-support/integration-module';
import { CreateExpenseDto, UpdateExpenseDto } from './dto/expense.dto';
import { ExpensesService } from './expenses.service';

describe('Thông báo khi tạo khoản chi — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let expenses: ExpensesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    expenses = moduleRef.get(ExpensesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const dtoFor = (g: { memberIds: string[] }, paidBy: string): CreateExpenseDto =>
    ({
      title: 'Ăn trưa',
      amount: '90000',
      paidByMemberId: paidBy,
      spentAt: new Date().toISOString(),
      split: { kind: 'EQUAL', participants: g.memberIds }
    }) as CreateExpenseDto;

  const typesFor = async (userId: string): Promise<string[]> =>
    (await ds.query<{ type: string }[]>(`SELECT type FROM notifications WHERE user_id = $1 ORDER BY type`, [userId])).map(
      (row) => row.type
    );

  it('người tạo trả tiền: các thành viên còn lại nhận EXPENSE_CREATED, người tạo thì không', async () => {
    const g = await seedGroup(ds, 3);
    await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));

    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED']));
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED']);
    expect(await typesFor(g.userIds[0])).toEqual([]);
  });

  it('ghi hộ người khác trả: người trả nhận EXPENSE_PAID_BY_YOU và KHÔNG nhận thêm EXPENSE_CREATED', async () => {
    const g = await seedGroup(ds, 3);
    // user 0 nhập hộ, member 1 là người đã trả
    await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[1]));

    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_PAID_BY_YOU']));
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED']);
  });

  it('gửi lại cùng Idempotency-Key → KHÔNG thông báo lần hai (hàng đợi ngoại tuyến gửi lại không được nhân đôi thông báo)', async () => {
    const g = await seedGroup(ds, 2);
    const key = randomUUID();
    const dto = dtoFor(g, g.memberIds[0]);

    await expenses.createExpenseOnce(g.groupId, g.userIds[0], dto, key);
    await eventually(async () => expect(await typesFor(g.userIds[1])).toHaveLength(1));
    await expenses.createExpenseOnce(g.groupId, g.userIds[0], dto, key);
    await new Promise((resolve) => setTimeout(resolve, 300));

    expect(await typesFor(g.userIds[1])).toHaveLength(1);
  });

  it('sửa khoản chi → người tham gia (trừ người sửa) nhận EXPENSE_UPDATED', async () => {
    const g = await seedGroup(ds, 3);
    const created = await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));
    await eventually(async () => expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED']));

    // khoản chi mới tạo có version = 1
    await expenses.updateExpense(created.id, g.userIds[0], { version: 1, title: 'Ăn tối' } as UpdateExpenseDto);

    await eventually(async () =>
      expect(await typesFor(g.userIds[1])).toEqual(['EXPENSE_CREATED', 'EXPENSE_UPDATED'])
    );
    expect(await typesFor(g.userIds[2])).toEqual(['EXPENSE_CREATED', 'EXPENSE_UPDATED']);
    expect(await typesFor(g.userIds[0])).toEqual([]); // người sửa không tự nhận thông báo của mình
  });

  it('thông báo hỏng → khoản chi VẪN được tạo và trả về bình thường (nguyên tắc lõi)', async () => {
    jest.spyOn(NotificationsService.prototype, 'enqueue').mockRejectedValue(new Error('FCM sập'));
    const g = await seedGroup(ds, 2);

    const created = await expenses.createExpense(g.groupId, g.userIds[0], dtoFor(g, g.memberIds[0]));

    expect(created.id).toBeDefined();
    const [{ n }] = await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM expenses WHERE group_id = $1`, [g.groupId]);
    expect(n).toBe('1');
  });

  it('khoản chi bị từ chối (chia tiền sai) → không có thông báo nào', async () => {
    const g = await seedGroup(ds, 2);
    const bad = {
      ...dtoFor(g, g.memberIds[0]),
      split: { kind: 'EXACT', participants: [{ memberId: g.memberIds[0], amount: '1' }] }
    } as unknown as CreateExpenseDto;

    await expect(expenses.createExpense(g.groupId, g.userIds[0], bad)).rejects.toBeDefined();
    await new Promise((resolve) => setTimeout(resolve, 300));

    expect(await typesFor(g.userIds[1])).toEqual([]);
  });
});
```

Run: `cd backend && npm run test:integration -- expense-notifications`
Expected: FAIL — 4 test thất bại (tạo ×3 và sửa ×1; ca "thông báo hỏng" và "bị từ chối" đang qua vì chưa có thông báo nào) (chưa có thông báo nào, vì `dispatchNotificationAsync` hiện chỉ `setTimeout` ghi log).

- [ ] **Step 6: Sửa `ExpensesService`**

Trong `backend/src/modules/expenses/expenses.service.ts`:

1. Thêm import:

```ts
import { formatVnd } from 'src/modules/notifications/notification-text';
import { EnqueueInput, NotificationsService } from 'src/modules/notifications/notifications.service';
```

2. Thêm tham số cuối của constructor:

```ts
    private readonly groupsService: GroupsService,
    private readonly ledgerService: LedgerService,
    private readonly notificationsService: NotificationsService
  ) {}
```

3. Thay dòng `this.dispatchNotificationAsync({ type: 'EXPENSE_CREATED', groupId, expenseId: expense.id });` (trong `createExpense`) bằng:

```ts
    // Đặt SAU khối kiểm Idempotency-Key replay ở đầu hàm: gửi lại cùng khoá trả về sớm, không bao giờ chạm tới đây.
    this.notifyExpenseCreated(actorUserId, expense, Object.keys(shares));
```

4. Trong `updateExpense`, thay dòng `this.dispatchNotificationAsync({ type: 'EXPENSE_UPDATED', groupId: saved.groupId, expenseId: saved.id });` bằng:

```ts
    this.notifyExpenseUpdated(actorUserId, saved, shareEntities);
```

5. Thay toàn bộ phương thức `private dispatchNotificationAsync(...)` (cùng dòng `TODO(notifications)` và `setTimeout` bên trong) bằng:

```ts
  /**
   * Người tham gia chia (trừ người tạo) nhận EXPENSE_CREATED. Nếu người tạo ghi hộ người khác trả tiền
   * thì người trả nhận EXPENSE_PAID_BY_YOU THAY CHO EXPENSE_CREATED — không nhận cả hai cho một khoản chi.
   * Mọi truy vấn phụ nằm trong thunk nên lỗi ở đây không chạm tới nghiệp vụ (QĐ-14).
   */
  private notifyExpenseCreated(actorUserId: string, expense: ExpenseEntity, shareMemberIds: string[]): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(expense.groupId);
      const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
      const data = { type: 'EXPENSE_CREATED', groupId: expense.groupId, expenseId: expense.id };
      const summary = `${expense.title} · ${formatVnd(expense.amount)}`;

      const payerUserId = userOfMember.get(expense.paidByMemberId);
      const payerToNotify = payerUserId && payerUserId !== actorUserId ? payerUserId : null;
      const participants = shareMemberIds
        .map((memberId) => userOfMember.get(memberId))
        .filter((userId) => userId && userId !== actorUserId && userId !== payerToNotify);

      const inputs: EnqueueInput[] = [];
      if (participants.length > 0) {
        inputs.push({ type: 'EXPENSE_CREATED', recipientIds: participants, title: 'Khoản chi mới', body: summary, data });
      }
      if (payerToNotify) {
        inputs.push({
          type: 'EXPENSE_PAID_BY_YOU',
          recipientIds: [payerToNotify],
          title: 'Có người ghi bạn đã trả tiền',
          body: summary,
          data
        });
      }
      return inputs;
    });
  }

  /**
   * Người có phần trong khoản chi và người trả (trừ người sửa) nhận EXPENSE_UPDATED. Loại này TẮT ĐƯỢC
   * (spec Mục 6.6): sửa nhiều lần sinh nhiều thông báo, người nhận phải có quyền từ chối.
   * Mọi lần sửa đều thông báo, kể cả chỉ đổi mô tả — chưa có giới hạn tần suất.
   */
  private notifyExpenseUpdated(actorUserId: string, expense: ExpenseEntity, shares: ExpenseShareEntity[]): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(expense.groupId);
      const userOfMember = new Map(members.map((m) => [m.id, m.userId]));
      const memberIds = new Set([expense.paidByMemberId, ...shares.map((s) => s.groupMemberId)]);
      const recipients = [...memberIds].map((id) => userOfMember.get(id)).filter((userId) => userId && userId !== actorUserId);
      if (recipients.length === 0) return [];
      return [
        {
          type: 'EXPENSE_UPDATED',
          recipientIds: recipients,
          title: 'Khoản chi đã được sửa',
          body: `${expense.title} · ${formatVnd(expense.amount)}`,
          data: { type: 'EXPENSE_UPDATED', groupId: expense.groupId, expenseId: expense.id }
        }
      ];
    });
  }
```

6. Kiểm tra `this.logger` còn chỗ dùng nào khác không:

```bash
grep -n "this.logger" backend/src/modules/expenses/expenses.service.ts
```

Nếu ra rỗng thì xoá luôn dòng `private readonly logger = new Logger(ExpensesService.name);` và bỏ `Logger` khỏi import `@nestjs/common` (tránh cảnh báo biến thừa).

Trong `backend/src/modules/expenses/expenses.module.ts`: thêm `import { NotificationsModule } from 'src/modules/notifications/notifications.module';` và thêm `NotificationsModule` vào `imports`.

- [ ] **Step 7: Chạy lại, xác nhận qua**

Run: `cd backend && npm run test:integration -- expense`
Expected: PASS — `expense-notifications` (6 test) và `expense-idempotency`, `expense-search` có sẵn không hồi quy.

#### 12c — Thanh toán

- [ ] **Step 8: Viết test đơn vị (sẽ thất bại)**

Trong `backend/src/modules/settlements/settlements.service.spec.ts`:

1. Thêm import: `import { NotificationsService } from 'src/modules/notifications/notifications.service';`
2. Trong `buildService()`, thêm cạnh `const ledger = ...`:

```ts
  const notifications = { notifyAfterCommit: jest.fn() };
```

thêm vào mảng `providers`: `{ provide: NotificationsService, useValue: notifications }`, và thêm `notifications` vào object trả về: `return { service: ..., repo, groups, balances, expenses, ledger, notifications };`

3. Thêm helper dưới các hàm `memberOf`/`makeSettlement`:

```ts
/** Chạy thunk mà service đã đưa cho notifyAfterCommit và trả danh sách thông báo nó dựng ra. */
export async function builtNotifications(notifications: { notifyAfterCommit: jest.Mock }, callIndex = 0) {
  const build = notifications.notifyAfterCommit.mock.calls[callIndex][0] as () => Promise<unknown[]>;
  return build();
}
```

4. Thêm một `describe` mới ở cuối file:

```ts
describe('SettlementsService — thông báo', () => {
  // B là người trả, A là người nhận (xem makeSettlement). Bản dựng: groups.getActiveMembers có A, B, C.
  function withMemberships(groups: { getMembership: jest.Mock }) {
    const byUser: Record<string, GroupMemberEntity> = {
      [A.userId]: memberOf(A),
      [B.userId]: memberOf(B),
      [C.userId]: memberOf(C)
    };
    groups.getMembership.mockImplementation((_g: string, userId: string) => Promise.resolve(byUser[userId] ?? null));
  }

  it('createManual → người NHẬN nhận SETTLEMENT_AWAITING_CONFIRMATION', async () => {
    const { service, balances, notifications } = await buildService();
    balances.getBalances.mockResolvedValue({ [A.memberId]: '100000', [B.memberId]: '-50000' });

    await service.createManual(memberOf(B), { toMemberId: A.memberId, amount: '30000' });

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({
        type: 'SETTLEMENT_AWAITING_CONFIRMATION',
        recipientIds: [A.userId],
        body: '30.000đ',
        data: expect.objectContaining({ groupId: GROUP_ID }) as unknown
      })
    ]);
  });

  it('markPaid (người trả báo đã chuyển) → người nhận nhận SETTLEMENT_AWAITING_CONFIRMATION', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

    await service.markPaid('settlement-1', B.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_AWAITING_CONFIRMATION', recipientIds: [A.userId] })
    ]);
  });

  it('confirm → người TRẢ nhận SETTLEMENT_CONFIRMED, đúng một lần dù confirm gọi completeSettlement', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

    await service.confirm('settlement-1', A.userId);

    expect(notifications.notifyAfterCommit).toHaveBeenCalledTimes(1);
    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_CONFIRMED', recipientIds: [B.userId] })
    ]);
  });

  it('completeSettlement từ webhook cũng thông báo cho người trả — một chỗ phủ cả hai đường', async () => {
    const { service, repo, notifications } = await buildService();
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', amount: '30000' }));

    await service.completeSettlement('settlement-1', '28000', B.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_CONFIRMED', recipientIds: [B.userId], body: '28.000đ' })
    ]);
  });

  it('người nhận từ chối → người TRẢ nhận SETTLEMENT_REJECTED (đối phương của người thao tác)', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'AWAITING_CONFIRMATION' }));

    await service.decline('settlement-1', A.userId);

    expect(await builtNotifications(notifications)).toEqual([
      expect.objectContaining({ type: 'SETTLEMENT_REJECTED', recipientIds: [B.userId] })
    ]);
  });

  it('cancel không phát thông báo nào', async () => {
    const { service, repo, groups, notifications } = await buildService();
    withMemberships(groups);
    repo.findOne.mockResolvedValue(makeSettlement({ status: 'PENDING', createdByMemberId: A.memberId }));

    await service.cancel('settlement-1', A.userId);

    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });

  it('createSelfPay (dòng PENDING chờ QR) không thông báo — chưa có ai đang chờ xác nhận', async () => {
    const { service, balances, notifications } = await buildService();
    balances.getBalances.mockResolvedValue({ [A.memberId]: '100000', [B.memberId]: '-50000' });

    await service.createSelfPay(memberOf(B), { toMemberId: A.memberId, amount: '30000' });

    expect(notifications.notifyAfterCommit).not.toHaveBeenCalled();
  });
});
```

Run: `cd backend && npx jest src/modules/settlements/settlements.service.spec`
Expected: FAIL — `notifyAfterCommit` chưa được gọi (service chưa có dependency).

- [ ] **Step 9: Sửa `SettlementsService`**

Trong `backend/src/modules/settlements/settlements.service.ts`:

1. Thêm import:

```ts
import { formatVnd } from 'src/modules/notifications/notification-text';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
```

2. Thêm kiểu và bảng tiêu đề ngay trên `type CreateKind`:

```ts
type SettlementNoticeType = 'SETTLEMENT_AWAITING_CONFIRMATION' | 'SETTLEMENT_CONFIRMED' | 'SETTLEMENT_REJECTED';

const SETTLEMENT_NOTICE_TITLE: Record<SettlementNoticeType, string> = {
  SETTLEMENT_AWAITING_CONFIRMATION: 'Có người báo đã chuyển tiền cho bạn',
  SETTLEMENT_CONFIRMED: 'Thanh toán đã được xác nhận',
  SETTLEMENT_REJECTED: 'Thanh toán bị từ chối'
};
```

3. Thêm tham số cuối của constructor: `private readonly notificationsService: NotificationsService`.

4. Trong `create()`, ngay trước `return saved;`, thêm:

```ts
    // Chỉ dòng tạo thẳng ở AWAITING_CONFIRMATION (người trả báo đã chuyển) mới có ai đó đang chờ.
    if (saved.status === 'AWAITING_CONFIRMATION') {
      this.notifySettlement('SETTLEMENT_AWAITING_CONFIRMATION', saved, 'PAYEE');
    }
```

5. Trong `applyTransition()`, ngay trước `return saved;`, thêm:

```ts
    // Gửi cho ĐỐI PHƯƠNG của người thao tác. cancel không thông báo.
    const counterpart = membership.id === saved.payerMemberId ? 'PAYEE' : 'PAYER';
    if (action === 'MARK_PAID') this.notifySettlement('SETTLEMENT_AWAITING_CONFIRMATION', saved, 'PAYEE');
    else if (action === 'DECLINE') this.notifySettlement('SETTLEMENT_REJECTED', saved, counterpart);
```

6. Trong `completeSettlement()`, ngay trước `return saved;` (sau khối `ledgerService.appendAfterCommit`), thêm:

```ts
    // Đặt ở đây (không phải ở `confirm`) để đường webhook cũng thông báo — một chỗ phủ cả hai đường.
    this.notifySettlement('SETTLEMENT_CONFIRMED', saved, 'PAYER');
```

7. Thêm phương thức private (cạnh `toLedgerData`):

```ts
  /** Mọi tra cứu (thành viên → người dùng) nằm trong thunk để lỗi ở đây không chạm tới nghiệp vụ (QĐ-14). */
  private notifySettlement(type: SettlementNoticeType, settlement: SettlementEntity, to: 'PAYER' | 'PAYEE'): void {
    this.notificationsService.notifyAfterCommit(async () => {
      const members = await this.groupsService.getActiveMembers(settlement.groupId);
      const memberId = to === 'PAYER' ? settlement.payerMemberId : settlement.payeeMemberId;
      const recipient = members.find((m) => m.id === memberId)?.userId;
      if (!recipient) return []; // người nhận đã rời nhóm — không có ai để báo
      return [
        {
          type,
          recipientIds: [recipient],
          title: SETTLEMENT_NOTICE_TITLE[type],
          body: formatVnd(settlement.amount),
          data: { type, groupId: settlement.groupId, settlementId: settlement.id }
        }
      ];
    });
  }
```

Trong `backend/src/modules/settlements/settlements.module.ts`: thêm import `NotificationsModule` và thêm vào `imports`.

- [ ] **Step 10: Chạy lại, xác nhận qua**

Run: `cd backend && npx jest src/modules/settlements`
Expected: PASS — spec cũ và 7 test mới.

#### 12d — Được thêm vào nhóm

- [ ] **Step 11: Viết test đơn vị (sẽ thất bại)**

Trong `backend/src/modules/groups/groups.service.spec.ts`:

1. Thêm import: `import { NotificationsService } from '../notifications/notifications.service';`
2. Thêm khai báo biến cạnh `let ledgerService`: `let notificationsService: { notifyAfterCommit: jest.Mock };`
3. Trong `beforeEach`, thêm sau `ledgerService = { appendSafe: jest.fn() };`: `notificationsService = { notifyAfterCommit: jest.fn() };`
4. Thêm đối số cuối vào lời gọi `new GroupsService(...)` (sau `balanceChecker`): `notificationsService as unknown as NotificationsService`
5. Trong `describe('addMember', ...)`, thêm hai test:

```ts
    it('thông báo GROUP_MEMBER_ADDED cho người được thêm khi người thêm là người khác', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2', 'user-1');

      expect(notificationsService.notifyAfterCommit).toHaveBeenCalledTimes(1);
      const build = notificationsService.notifyAfterCommit.mock.calls[0][0] as () => Promise<unknown[]>;
      expect(await build()).toEqual([
        {
          type: 'GROUP_MEMBER_ADDED',
          recipientIds: ['user-2'],
          title: 'Bạn được thêm vào nhóm',
          body: 'Bạn vừa được thêm vào nhóm "Du lịch Đà Lạt"',
          data: { type: 'GROUP_MEMBER_ADDED', groupId: 'group-1' }
        }
      ]);
    });

    it('tự vào nhóm (người thêm chính là người được thêm, vd quét QR) → không thông báo cho chính mình', async () => {
      groupRepo.findOne.mockResolvedValue(makeGroup());
      usersService.findByIds.mockResolvedValue([{ id: 'user-2', displayName: 'Bình', avatarUrl: null }]);
      memberRepo.findOne.mockResolvedValue(null);
      memberRepo.save.mockResolvedValue(makeMember({ id: 'member-2', userId: 'user-2', role: 'MEMBER' }));

      await service.addMember('group-1', 'user-2', 'user-2');

      expect(notificationsService.notifyAfterCommit).not.toHaveBeenCalled();
    });
```

Run: `cd backend && npx jest src/modules/groups/groups.service.spec`
Expected: FAIL — hai test mới thất bại (`notifyAfterCommit` chưa được gọi).

- [ ] **Step 12: Sửa `GroupsService`**

Trong `backend/src/modules/groups/groups.service.ts`:

1. Thêm import: `import { NotificationsService } from '../notifications/notifications.service';`
2. Thêm tham số cuối của constructor (sau `BALANCE_CHECKER`): `private readonly notificationsService: NotificationsService`
3. Trong `addMember()`, ngay sau khối `this.ledgerService.appendSafe({ ... });` và trước `return { id: member.id, ... }`, thêm:

```ts

    // `addMember` là cửa duy nhất để vào nhóm (lời mời cũng gọi qua đây). Tự vào thì không báo cho chính mình.
    if (userId !== actorUserId) {
      this.notificationsService.notifyAfterCommit(async () => {
        const group = await this.findGroupOrThrow(groupId);
        return [
          {
            type: 'GROUP_MEMBER_ADDED',
            recipientIds: [userId],
            title: 'Bạn được thêm vào nhóm',
            body: `Bạn vừa được thêm vào nhóm "${group.name}"`,
            data: { type: 'GROUP_MEMBER_ADDED', groupId }
          }
        ];
      });
    }
```

Trong `backend/src/modules/groups/groups.module.ts`: thêm `import { NotificationsModule } from '../notifications/notifications.module';` và thêm `NotificationsModule` vào `imports` (cạnh `UsersModule`).

- [ ] **Step 13: Chạy toàn bộ test đơn vị — bắt mọi chỗ vỡ do đổi constructor**

Run: `cd backend && npm test`
Expected: PASS toàn bộ. Nếu spec nào khác (ví dụ `payment-intents.service.spec.ts`, `group-invites.service.spec.ts`) vỡ vì thiếu provider `NotificationsService`, thêm `{ provide: NotificationsService, useValue: { notifyAfterCommit: jest.fn() } }` vào danh sách provider của spec đó — **không** sửa mã nguồn để chiều test.

- [ ] **Step 14: Checkpoint — dừng và báo cáo**

Tóm tắt cho người dùng: bốn điểm phát đã cắm (khoản chi phát cả tạo lẫn sửa), file no-op bị xoá. Chờ đồng ý rồi mới chạy:

```bash
git add backend/src/modules/friendships backend/src/modules/expenses backend/src/modules/settlements backend/src/modules/groups
git commit -m "feat(notifications): cắm thông báo vào kết bạn, khoản chi, thanh toán và thêm thành viên"
```

---

### Task 13: Nghiệm thu toàn bộ

**Files:** không tạo file mới (ngoại trừ bước 4).

- [ ] **Step 1: Toàn bộ test đơn vị**

Run: `cd backend && npm test`
Expected: PASS, 0 fail.

- [ ] **Step 2: Toàn bộ test tích hợp**

Run: `cd backend && npm run test:db:up && npm run test:integration`
Expected: PASS, 0 fail (gồm các spec tích hợp có sẵn của expenses, settlements, sync, groups).

- [ ] **Step 3: Lint và biên dịch (không dùng `--fix`)**

```bash
cd backend && npx eslint "src/modules/notifications/**/*.ts" "src/test-support/**/*.ts" "src/modules/friendships/**/*.ts" "src/modules/expenses/expenses.service.ts" "src/modules/settlements/settlements.service.ts" "src/modules/groups/groups.service.ts" && npx prettier --check "src/modules/notifications/**/*.ts" "src/test-support/**/*.ts" && npm run build
```

Expected: không lỗi lint, Prettier báo "All matched files use Prettier code style", build thành công. (Script `npm run lint` của repo có `--fix` nên **không** dùng ở đây để khỏi sửa lan sang file ngoài phạm vi.) Nếu Prettier báo lệch ở file mới, chạy `npx prettier --write` đúng file đó.

- [ ] **Step 4: Rà soát bằng grep các ràng buộc toàn cục**

```bash
cd backend
echo "--- cấm gọi thẳng runOnTransactionCommit ngoài notifications và ledger ---"
grep -rn "runOnTransactionCommit" src --include=*.ts | grep -v "\.spec\.ts" | grep -v "modules/notifications/notifications.service.ts\|modules/ledger/ledger.service.ts"
echo "--- cấm save(mảng) / vòng lặp ghi trong module thông báo ---"
grep -rn "\.save(" src/modules/notifications --include=*.ts | grep -v "\.spec\.ts" | grep -v "notification-channels.service.ts"
echo "--- còn sót placeholder/TODO thông báo ---"
grep -rn "dispatchNotificationAsync\|TODO(notifications)\|TODO(G3-3)\|NoopFriendNotificationDispatcher" src --include=*.ts
```

Expected: cả ba lệnh **không in ra gì** (riêng `notification-channels.service.ts` được loại khỏi lệnh hai vì nó ghi đúng một dòng danh mục mỗi lần, không phải ghi hàng loạt).

- [ ] **Step 5: Báo cáo cuối cho người dùng**

Báo rõ, không làm nhẹ:
- Số test đơn vị / tích hợp đã chạy và kết quả thực tế.
- **Chưa kiểm chứng được bằng máy:** gửi push thật qua FCM (cần `FIREBASE_SERVICE_ACCOUNT_JSON` thật và một thiết bị Android có app mobile — G3-3e); chạy `npm run migration:run` lên DB dev/deploy (cố ý không chạy).
- Việc cần người dùng quyết: thêm biến `FIREBASE_SERVICE_ACCOUNT_JSON` vào môi trường deploy; chạy migration lên DB thật khi sẵn sàng.
- Các hạng mục chủ ý bỏ ở mục "Phạm vi" (`DEBT_REMINDER`, `RECURRING_EXPENSE_DUE`).

---

## Self-Review

**1. Phủ spec.**

| Spec | Task |
|---|---|
| QĐ-1 hàng đợi là bảng Postgres | 2, 5 |
| QĐ-2 ghi sau commit | 6 (test rollback), 12 |
| QĐ-3 gọi thẳng sau commit + cron lưới | 5 (`tick`), 6 (`void drain()`), 7 (`ScheduleModule`) |
| QĐ-4 vòng rút cạn + cờ | 5 |
| QĐ-5 ba nhánh lỗi | 3, 4, 5 |
| QĐ-6 hạn dùng / EXPIRED | 3, 5, 6 |
| QĐ-7 ngưỡng bỏ cuộc thấp | 3 (`MAX_ATTEMPTS`), 5 |
| QĐ-8 in-app không phải kênh | 6 (test "tắt PUSH vẫn có hộp thư"), 8, 10 |
| QĐ-9 loại là hằng, kênh là bảng | 3, 2 |
| QĐ-10 kênh không adapter bị từ chối | 9 |
| QĐ-11 thiếu Firebase vẫn chạy | 1, 4, 5 |
| QĐ-12 chỉ PUSH | 4, 7 |
| QĐ-13 SKIPPED khi đã đọc | 5 |
| QĐ-14 `notifyAfterCommit` | 6, 12 |
| QĐ-15 nhận việc nguyên tử | 5 |
| QĐ-16 gom mẻ | 5 + 6 (test đếm câu lệnh), 10 |
| Mục 4.5 trần 65.535 tham số | Global Constraints, 6 |
| Mục 9.1 API người dùng | 8, 10 |
| Mục 9.2 API quản trị + broadcast | 6, 9, 11 |
| Mục 7.5 `unhandledRejection` | 7 |
| Mục 12 điểm cắm mã hiện có | 12 |

Không có khoảng trống nào chưa có task. Ba hạng mục chủ ý không làm đã nêu ở "Phạm vi" cùng lý do.

**2. Quét placeholder.** Không có "TBD/TODO/xử lý sau" trong bước nào; mọi bước mã đều có khối mã đầy đủ. Hai chỗ điều kiện được kiểm bằng lệnh cụ thể thay vì mô tả mơ hồ: tên mã mạng của `firebase-admin` (Task 1 bước 2) và việc `this.logger` còn dùng hay không (Task 12 bước 6.6).

**3. Nhất quán kiểu.** `notifyAfterCommit(build: () => Promise<EnqueueInput[]>)`, `enqueue(): Promise<{inbox, push}>`, `ChannelSendItem/Result`, `classifyPushError(code)`, `aggregateTokenResults → DeliveryVerdict {outcome, error, deadTokens}` và ánh xạ `deadTokens → deadTargets` ở `PushAdapter` — đã đối chiếu giữa Task 3, 4, 5, 6, 12. `NotificationsFriendNotificationDispatcher` dùng thống nhất ở Task 12 (tên file, class, module).

**4. Điều plan này quyết mà spec chưa nói** — người dùng nên xác nhận:
- Thêm loại thứ 11 `EXPENSE_UPDATED` (không bắt buộc, theo yêu cầu của người dùng); không phát `DEBT_REMINDER` / `RECURRING_EXPENSE_DUE` (lý do ở "Phạm vi").
- `sendEach` thay `sendEachForMulticast` (đã sửa spec).
- Thêm `UNIQUE (notification_id, channel_key)` và `created_at timestamptz(3)`.
- `PUT /notification-settings` nhận `{ items: [...] }` chứ không phải mảng trần (ValidationPipe không kiểm mảng gốc gọn được).
- `broadcast` đi qua đúng đường `enqueue` thay vì `INSERT … SELECT` từ `users`; mỗi lần chỉ giữ ≤1.000 id trong bộ nhớ.
- Một dòng `REJECTED` báo cho **đối phương của người thao tác** (khớp cả đường `decline` của người trả lẫn người nhận).
- Handler `unhandledRejection` áp cho **mọi** promise bị bỏ quên của tiến trình, không riêng thông báo.
- `isDraining` nay chỉ còn là tối ưu: chống gửi trùng do câu nhận việc nguyên tử đảm nhiệm.
