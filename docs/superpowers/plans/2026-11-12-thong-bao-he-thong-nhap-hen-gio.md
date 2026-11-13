# Thông báo hệ thống — bản nháp và hẹn giờ: Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Admin soạn thông báo hệ thống thành bản nháp, hẹn giờ gửi hoặc bấm "Gửi ngay"; thông báo hệ thống đẩy thẳng qua FCM (không qua dispatcher, không tạo `notification_deliveries`) và lưu số push thành công / lỗi một lần lúc gửi.

**Architecture:** Bảng mới `announcements` (DRAFT → SCHEDULED → SENT). Mọi chuyển trạng thái là một câu `UPDATE … WHERE status IN (…)` nên "Gửi ngay" đua với cron chỉ một bên thắng. `AnnouncementsService` (mới) nhận việc rồi gọi `NotificationsService.broadcast()` — nay chỉ ghi hộp thư và gọi lại một callback cho từng mẻ — và tự đẩy mẻ đó qua `PushAdapter.sendToTokens()` (mới). Mobile: màn danh sách ba tab + màn soạn thay hộp thoại cũ.

**Tech Stack:** NestJS 10 + TypeORM (Postgres/Neon), `@nestjs/schedule` (đã cài), `firebase-admin` (đã cài); Flutter + Riverpod + Dio.

**Spec:** [docs/superpowers/specs/2026-11-12-thong-bao-he-thong-nhap-hen-gio-design.md](../specs/2026-11-12-thong-bao-he-thong-nhap-hen-gio-design.md)

## Global Constraints

- Tiếng Việt có dấu đầy đủ cho mọi chuỗi hiển thị, comment, tên test.
- **Không tự `git commit`.** Bước "Commit" ở mỗi task nghĩa là: dừng, tóm tắt thay đổi, hỏi người dùng; chỉ commit khi được đồng ý.
- Giữ kiểu xuống dòng gốc của từng file (repo trộn LF/CRLF). Sửa bằng Edit tool; không dùng Python ghi file.
- Test mobile chạy tuần tự: `flutter test -j 1 …` (song song bị treo — lỗi có sẵn).
- Test tích hợp backend chạy trên Neon dùng chung (`DATABASE_URL`): **không** gọi `sendDue()` không có phạm vi trong test; tiêu đề dữ liệu test bắt đầu bằng `[TEST]` và được dọn sau khi chạy.
- `ds.query()` của TypeORM với câu `UPDATE`/`DELETE … RETURNING` trả **`[rows, rowCount]`**, không phải `rows` ([PostgresQueryRunner.js:198-202](../../../backend/node_modules/typeorm/driver/postgres/PostgresQueryRunner.js)). Luôn `const [rows] = await this.ds.query<[T[], number]>(…)`.
- Câu nhận việc gửi phải **commit trước** rồi mới gửi — không bọc `@Transactional()` quanh `sendNow` / `sendDue` / `deliver`.
- Tiêu đề ≤ 200 ký tự, nội dung ≤ 2.000 ký tự (như `BroadcastNotificationDto` hiện tại).
- Cron: `@Cron('* * * * *', { name: 'announcements', waitForCompletion: true })`.

## Cấu trúc file

**Backend** (`backend/src/modules/notifications/`)

| File | Việc |
|---|---|
| `channels/push.adapter.ts` (sửa) | Thêm `sendToTokens(messages)` — gửi lô ≤500, trả `{success, failure, deadTokens, errorCodes}` |
| `notifications.service.ts` (sửa) | Tách `insertInbox`; `broadcast(title, body, onChunk)` chỉ ghi hộp thư, gọi `onChunk` cho mỗi mẻ |
| `../../database/migrations/1757700059000-CreateAnnouncements.ts` (mới) | Bảng `announcements` |
| `entities/announcement.entity.ts` (mới) | Entity |
| `dto/announcement.dto.ts` (mới) | DTO tạo / sửa / hẹn giờ / lọc / phản hồi |
| `constants/notification-error-code.constant.ts` (sửa) | 4 mã lỗi `ANNOUNCEMENT_*` |
| `announcements.service.ts` (mới) | CRUD + chuyển trạng thái + `sendNow` / `sendDue` / `deliver` |
| `admin-announcements.controller.ts` (mới) | 7 endpoint `/admin/announcements…` |
| `admin-notifications.controller.ts` (sửa) | Bỏ `POST notifications/broadcast` |
| `dto/notification.dto.ts` (sửa) | Bỏ `BroadcastNotificationDto` |
| `notifications.module.ts` (sửa) | Đăng ký entity, service, controller |
| `../../test-support/integration-module.ts` (sửa) | Thêm `AnnouncementEntity` vào `ENTITIES` |

**Mobile** (`mobile/lib/features/`)

| File | Việc |
|---|---|
| `admin/data/announcements_api.dart` (mới) | Model `Announcement`, `AnnouncementStatus`, `sentSummary()`, `AnnouncementsApi`, provider |
| `admin/presentation/announcements_screen.dart` (mới) | Ba tab Nháp / Đã hẹn / Đã gửi + nút "Soạn mới" |
| `admin/presentation/announcement_compose_screen.dart` (mới) | Màn soạn / sửa / xem |
| `admin/presentation/admin_screen.dart` (sửa) | Thẻ "Đẩy thông báo" mở màn mới; bỏ `_BroadcastDialog` |
| `notifications/data/notifications_api.dart`, `notifications/domain/notification_models.dart` (sửa) | Bỏ `broadcast` / `BroadcastResult` |

---

### Task 1: `PushAdapter.sendToTokens` — gửi lô và đếm

**Files:**
- Modify: `backend/src/modules/notifications/channels/push.adapter.ts`
- Test: `backend/src/modules/notifications/channels/push.adapter.spec.ts`

**Interfaces:**
- Produces:
  ```ts
  export interface PushMessage { token: string; title: string; body: string; data: Record<string, string>; ttlMs: number }
  export interface PushBatchResult { success: number; failure: number; deadTokens: string[]; errorCodes: Map<string, number> }
  PushAdapter.sendToTokens(messages: PushMessage[]): Promise<PushBatchResult>
  ```
  `failure` gồm cả token chết; `errorCodes` chỉ đếm lỗi **không phải** token chết, khoá là mã FCM hoặc `'NETWORK'` khi lệnh hỏng không có mã.

- [ ] **Step 1: Viết test hỏng** — thêm vào cuối `describe('PushAdapter', …)` trong `push.adapter.spec.ts`:

```ts
  describe('sendToTokens', () => {
    const msg = (token: string) => ({ token, title: 'T', body: 'B', data: { notificationId: `n-${token}` }, ttlMs: 60_000 });

    it('cắt ≤500 tin/lệnh và cộng số thành công', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));

      const result = await adapter.sendToTokens(Array.from({ length: 1200 }, (_, i) => msg(`t${i}`)));

      expect(sendEach.mock.calls.map(([messages]) => messages.length)).toEqual([500, 500, 200]);
      expect(result).toEqual({ success: 1200, failure: 0, deadTokens: [], errorCodes: new Map() });
    });

    it('mỗi tin mang data riêng và ttl', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));

      await adapter.sendToTokens([msg('a')]);

      expect(sendEach.mock.calls[0][0][0]).toEqual({
        token: 'a',
        notification: { title: 'T', body: 'B' },
        data: { notificationId: 'n-a' },
        android: { ttl: 60_000, priority: 'high' }
      });
    });

    it('token chết vào deadTokens; lỗi khác gộp theo mã; cả hai đều tính failure', async () => {
      const { adapter } = adapterWith((token) =>
        token === 'dead'
          ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
          : token.startsWith('bad')
            ? { success: false, error: { code: 'messaging/mismatched-credential' } }
            : { success: true }
      );

      const result = await adapter.sendToTokens([msg('ok'), msg('dead'), msg('bad1'), msg('bad2')]);

      expect(result.success).toBe(1);
      expect(result.failure).toBe(3);
      expect(result.deadTokens).toEqual(['dead']);
      expect(result.errorCodes).toEqual(new Map([['messaging/mismatched-credential', 2]]));
    });

    it('cả lệnh ném lỗi không mã → cả lô tính failure dưới mã NETWORK, không ném ra ngoài', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));
      sendEach.mockRejectedValueOnce(new Error('ECONNRESET'));

      const result = await adapter.sendToTokens([msg('a'), msg('b')]);

      expect(result).toEqual({ success: 0, failure: 2, deadTokens: [], errorCodes: new Map([['NETWORK', 2]]) });
    });
  });
```

- [ ] **Step 2: Chạy, xác nhận hỏng**

Run: `cd backend && npx jest src/modules/notifications/channels/push.adapter.spec.ts`
Expected: FAIL — `adapter.sendToTokens is not a function`.

- [ ] **Step 3: Cài đặt** — trong `push.adapter.ts`, thêm import và kiểu ngay dưới `const FCM_BATCH = 500;`:

```ts
import { aggregateTokenResults, classifyPushError, TokenResult } from '../push-error';
```
(thay dòng import `aggregateTokenResults, TokenResult` hiện có)

```ts
/** Một tin đẩy thẳng — dùng cho thông báo hệ thống, không qua dispatcher. */
export interface PushMessage {
  token: string;
  title: string;
  body: string;
  data: Record<string, string>;
  ttlMs: number;
}

/** Kết quả một đợt đẩy thẳng. `failure` gồm cả token chết; `errorCodes` chỉ đếm lỗi không phải token chết. */
export interface PushBatchResult {
  success: number;
  failure: number;
  deadTokens: string[];
  errorCodes: Map<string, number>;
}
```

Thêm phương thức vào class, sau `send()`:

```ts
  /**
   * Đẩy thẳng một danh sách tin (mỗi tin một token, nội dung riêng) — thông báo hệ thống (spec 2026-11-12
   * Mục 4.1). Không thử lại: lỗi tính vào `failure` để admin thấy, chi tiết nằm trong log của người gọi.
   * Số thành công = số `responses[i].success`, tức đúng `BatchResponse.successCount` của firebase-admin.
   */
  async sendToTokens(messages: PushMessage[]): Promise<PushBatchResult> {
    const result: PushBatchResult = { success: 0, failure: 0, deadTokens: [], errorCodes: new Map() };
    const fail = (token: string, code: string | undefined) => {
      result.failure++;
      if (classifyPushError(code) === 'DEAD_TOKEN') {
        result.deadTokens.push(token);
        return;
      }
      const key = code ?? 'NETWORK';
      result.errorCodes.set(key, (result.errorCodes.get(key) ?? 0) + 1);
    };

    for (let i = 0; i < messages.length; i += FCM_BATCH) {
      const slice = messages.slice(i, i + FCM_BATCH);
      try {
        const response = await this.messaging.sendEach(
          slice.map((m) => ({
            token: m.token,
            notification: { title: m.title, body: m.body },
            data: m.data,
            android: { ttl: m.ttlMs, priority: 'high' as const }
          }))
        );
        response.responses.forEach((r, index) => {
          if (r.success) result.success++;
          else fail(slice[index].token, r.error?.code);
        });
      } catch (error) {
        const code = (error as { code?: string }).code;
        for (const m of slice) fail(m.token, code);
      }
    }
    return result;
  }
```

- [ ] **Step 4: Chạy, xác nhận qua**

Run: `cd backend && npx jest src/modules/notifications/channels/push.adapter.spec.ts`
Expected: PASS toàn bộ (cả các test `send()` cũ).

- [ ] **Step 5: Commit** — hỏi người dùng trước. Gợi ý: `feat(notifications): PushAdapter.sendToTokens đẩy lô và đếm kết quả`.

---

### Task 2: `NotificationsService.broadcast` chỉ ghi hộp thư, gọi callback từng mẻ

**Files:**
- Modify: `backend/src/modules/notifications/notifications.service.ts:99-166`
- Test: `backend/src/modules/notifications/notifications.service.integration.spec.ts:231-262`

**Interfaces:**
- Produces:
  ```ts
  export interface InboxRow { id: string; userId: string }
  NotificationsService.broadcast(title: string, body: string, onChunk: (rows: InboxRow[]) => Promise<void>): Promise<number>
  ```
  Trả số dòng hộp thư ghi được thật. **Không** tạo `notification_deliveries`, **không** gọi `dispatcher.drain()`. `onChunk` ném lỗi thì log rồi chạy tiếp mẻ sau.

- [ ] **Step 1: Viết lại test `describe('broadcast')`** — thay toàn bộ khối ở dòng 231-262:

```ts
  describe('broadcast', () => {
    const TITLE = '[TEST] Bảo trì';

    beforeAll(async () => {
      // Đảm bảo có hơn một mẻ (mẻ = 1.000) để test "mẻ hỏng thì chạy tiếp" có nghĩa.
      await ds.query(
        `INSERT INTO users (email, username)
         SELECT 'bc-' || gen_random_uuid() || '@test.local', 'b' FROM generate_series(1, 1200)`
      );
    });

    afterAll(async () => {
      await ds.query(`DELETE FROM notifications WHERE type = 'SYSTEM_ANNOUNCEMENT' AND title LIKE '[TEST]%'`);
    });

    const activeUsers = async () =>
      Number((await ds.query<{ n: string }[]>(`SELECT count(*) AS n FROM users WHERE status = 'ACTIVE'`))[0].n);

    it('ghi hộp thư cho MỌI người dùng đang hoạt động, gọi onChunk từng mẻ, KHÔNG tạo delivery', async () => {
      const total = await activeUsers();
      const seen: string[] = [];

      const inbox = await notifications.broadcast(TITLE, 'Hệ thống bảo trì lúc 2h sáng', async (rows) => {
        seen.push(...rows.map((r) => r.id));
      });

      expect(inbox).toBe(total);
      expect(seen).toHaveLength(total);
      const [{ n }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM notification_deliveries d JOIN notifications n ON n.id = d.notification_id
         WHERE n.id = ANY($1::uuid[])`,
        [seen.slice(0, 1000)]
      );
      expect(Number(n)).toBe(0);
    }, 120_000);

    it('một mẻ hỏng → các mẻ còn lại VẪN ghi; onChunk ném lỗi cũng không dừng vòng', async () => {
      const total = await activeUsers();
      jest.spyOn(notifications['notificationRepo'], 'insert').mockRejectedValueOnce(new Error('mẻ đầu hỏng'));
      jest.spyOn(Logger.prototype, 'error').mockImplementation();
      const onChunk = jest.fn().mockRejectedValue(new Error('callback hỏng'));

      const inbox = await notifications.broadcast(TITLE, 'Lần hai', onChunk);

      expect(inbox).toBe(total - 1000);
      expect(onChunk).toHaveBeenCalledTimes(Math.ceil((total - 1000) / 1000));
    }, 120_000);
  });
```

- [ ] **Step 2: Chạy, xác nhận hỏng**

Run: `cd backend && npm run test:integration -- notifications.service.integration.spec.ts`
Expected: FAIL — `broadcast` trả object `{inbox, push}` chứ không phải số; có delivery được tạo.

- [ ] **Step 3: Cài đặt** — trong `notifications.service.ts`:

Thêm sau `interface EnqueueInput`:

```ts
/** Một dòng hộp thư vừa ghi — đủ để đẩy push mang đúng `notificationId` của người nhận. */
export interface InboxRow {
  id: string;
  userId: string;
}
```

Thay `broadcast()` (dòng 99-128) bằng:

```ts
  /**
   * Thông báo hệ thống tới mọi người dùng đang hoạt động. CHỈ ghi hộp thư — phần đẩy do người gọi lo qua
   * `onChunk` (spec 2026-11-12 Mục 4.1: thông báo hệ thống không đi dispatcher, không tạo delivery).
   * CỐ Ý không bọc transaction: ghi được 499 dòng rồi dòng 500 hỏng mà rollback cả 499 là đổi một hỏng nhỏ
   * lấy một hỏng to. Đọc id theo keyset, mỗi lần ≤1.000 id.
   */
  async broadcast(title: string, body: string, onChunk: (rows: InboxRow[]) => Promise<void>): Promise<number> {
    let inbox = 0;
    let after = '00000000-0000-0000-0000-000000000000';
    for (;;) {
      const users = await this.ds.query<{ id: string }[]>(
        `SELECT id FROM users WHERE status = 'ACTIVE' AND id > $1::uuid ORDER BY id LIMIT $2`,
        [after, CHUNK]
      );
      if (users.length === 0) break;
      const rows = await this.insertInbox(
        { type: 'SYSTEM_ANNOUNCEMENT', title, body },
        users.map((u) => u.id)
      );
      if (rows.length > 0) {
        inbox += rows.length;
        try {
          await onChunk(rows);
        } catch (error) {
          this.logger.error('Xử lý mẻ sau khi ghi hộp thư thất bại — tin vẫn nằm trong hộp thư', error);
        }
      }
      after = users[users.length - 1].id;
    }
    return inbox;
  }
```

Thay `insertChunk()` (dòng 135-166) bằng hai hàm:

```ts
  /** Ghi hộp thư cho một mẻ. Hỏng thì log và trả mảng rỗng — không ném. */
  private async insertInbox(input: Omit<EnqueueInput, 'recipientIds'>, userIds: string[]): Promise<InboxRow[]> {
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
      return [];
    }
    return rows.map((r) => ({ id: r.id, userId: r.userId }));
  }

  private async insertChunk(input: EnqueueInput, userIds: string[]): Promise<{ inbox: number; push: number }> {
    const inbox = await this.insertInbox(input, userIds);
    if (inbox.length === 0) return { inbox: 0, push: 0 };
    try {
      const created = await this.ds.query<{ id: string }[]>(DELIVERY_SQL, [
        inbox.map((r) => r.id),
        [...MANDATORY_TYPES]
      ]);
      return { inbox: inbox.length, push: created.length };
    } catch (error) {
      // Xuống cấp lành: mất tiếng chuông, không mất thông tin — người dùng vẫn thấy tin trong hộp thư.
      this.logger.error('Xếp hàng gửi thất bại — người dùng vẫn thấy tin trong hộp thư', error);
      return { inbox: inbox.length, push: 0 };
    }
  }
```

Lưu ý: sau bước này `admin-notifications.controller.ts:68` (`return this.notifications.broadcast(dto.title, dto.body)`) không còn biên dịch — Task 5 xoá endpoint đó. Để `tsc` qua ngay trong task này, xoá luôn endpoint + DTO ở đây:

- `admin-notifications.controller.ts`: xoá khối comment + `@Post('notifications/broadcast') … broadcast(...) {…}` (dòng 56-69), xoá import `BroadcastNotificationDto`, `HttpCode` (nếu không còn dùng), và `NotificationsService` khỏi constructor + import nếu không còn dùng.
- `dto/notification.dto.ts`: xoá class `BroadcastNotificationDto` và các import class-validator chỉ nó dùng (`Length` nếu không còn chỗ khác dùng — kiểm bằng grep trong file).

- [ ] **Step 4: Chạy, xác nhận qua**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npm run test:integration -- notifications.service.integration.spec.ts`
Expected: tsc không lỗi; PASS toàn bộ file (cả các test `enqueue`/`notifyAfterCommit` cũ).

- [ ] **Step 5: Commit** — hỏi người dùng trước. Gợi ý: `refactor(notifications): broadcast chỉ ghi hộp thư, bỏ endpoint broadcast cũ`.

---

### Task 3: Bảng `announcements` + vòng đời nháp / hẹn giờ

**Files:**
- Create: `backend/src/database/migrations/1757700059000-CreateAnnouncements.ts`
- Create: `backend/src/modules/notifications/entities/announcement.entity.ts`
- Create: `backend/src/modules/notifications/dto/announcement.dto.ts`
- Create: `backend/src/modules/notifications/announcements.service.ts`
- Modify: `backend/src/modules/notifications/constants/notification-error-code.constant.ts`
- Modify: `backend/src/test-support/integration-module.ts` (mảng `ENTITIES`)
- Test: `backend/src/modules/notifications/announcements.integration.spec.ts`
- Test: `backend/src/modules/notifications/announcement.dto.spec.ts`

**Interfaces:**
- Consumes: `NotificationsService.broadcast`, `InboxRow` (Task 2); `PushAdapter.sendToTokens`, `PushMessage` (Task 1) — chỉ khai báo trong constructor ở task này, dùng ở Task 4.
- Produces:
  ```ts
  type AnnouncementStatus = 'DRAFT' | 'SCHEDULED' | 'SENT'
  class AnnouncementResponseDto { id; title; body; status; sendAt: string|null; sentAt: string|null; pushedCount: number|null; failedCount: number|null; createdAt: string; updatedAt: string }
  AnnouncementsService.list(status): Promise<AnnouncementResponseDto[]>
  AnnouncementsService.create(userId, { title, body }): Promise<AnnouncementResponseDto>
  AnnouncementsService.update(id, { title?, body? }): Promise<AnnouncementResponseDto>
  AnnouncementsService.remove(id): Promise<void>
  AnnouncementsService.schedule(id, sendAtIso: string): Promise<AnnouncementResponseDto>
  AnnouncementsService.unschedule(id): Promise<AnnouncementResponseDto>
  // dùng nội bộ ở Task 4:
  private rejection(id): Promise<BusinessException>
  private toDtoById(id): Promise<AnnouncementResponseDto>
  ```

- [ ] **Step 1: Mã lỗi** — `notification-error-code.constant.ts`, thêm 4 khoá vào object:

```ts
  ANNOUNCEMENT_NOT_FOUND: 'ANNOUNCEMENT_NOT_FOUND',
  ANNOUNCEMENT_ALREADY_SENT: 'ANNOUNCEMENT_ALREADY_SENT',
  ANNOUNCEMENT_INVALID_STATE: 'ANNOUNCEMENT_INVALID_STATE',
  ANNOUNCEMENT_SEND_AT_PAST: 'ANNOUNCEMENT_SEND_AT_PAST'
```

- [ ] **Step 2: Migration** — `1757700059000-CreateAnnouncements.ts`:

```ts
import { MigrationInterface, QueryRunner } from 'typeorm';

/** Thông báo hệ thống: nháp, hẹn giờ, đã gửi (spec 2026-11-12 Mục 4). */
export class CreateAnnouncements1757700059000 implements MigrationInterface {
  name = 'CreateAnnouncements1757700059000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "announcements" (
        "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        "title" varchar(200) NOT NULL,
        "body" text NOT NULL,
        "status" varchar(16) NOT NULL DEFAULT 'DRAFT',
        "send_at" timestamptz,
        "sent_at" timestamptz,
        "pushed_count" int,
        "failed_count" int,
        "created_by" uuid NOT NULL REFERENCES "users"("id"),
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "CHK_announcements_status" CHECK ("status" IN ('DRAFT', 'SCHEDULED', 'SENT')),
        CONSTRAINT "CHK_announcements_send_at" CHECK ("status" = 'SENT' OR ("status" = 'SCHEDULED') = ("send_at" IS NOT NULL))
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "IDX_announcements_due" ON "announcements" ("send_at") WHERE "status" = 'SCHEDULED'`
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE "announcements"`);
  }
}
```

- [ ] **Step 3: Entity** — `entities/announcement.entity.ts`:

```ts
import { Column, CreateDateColumn, Entity, PrimaryGeneratedColumn, UpdateDateColumn } from 'typeorm';

export type AnnouncementStatus = 'DRAFT' | 'SCHEDULED' | 'SENT';

/** Bảng `announcements` (spec 2026-11-12 Mục 4). Chuyển trạng thái đi bằng SQL thô có điều kiện — xem service. */
@Entity('announcements')
export class AnnouncementEntity {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 200 })
  title: string;

  @Column({ type: 'text' })
  body: string;

  @Column({ type: 'varchar', length: 16 })
  status: AnnouncementStatus;

  @Column({ name: 'send_at', type: 'timestamptz', nullable: true })
  sendAt: Date | null;

  @Column({ name: 'sent_at', type: 'timestamptz', nullable: true })
  sentAt: Date | null;

  @Column({ name: 'pushed_count', type: 'int', nullable: true })
  pushedCount: number | null;

  @Column({ name: 'failed_count', type: 'int', nullable: true })
  failedCount: number | null;

  @Column({ name: 'created_by', type: 'uuid' })
  createdBy: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;
}
```

Thêm `AnnouncementEntity` vào mảng `ENTITIES` trong `test-support/integration-module.ts` (import `src/modules/notifications/entities/announcement.entity`).

- [ ] **Step 4: DTO** — `dto/announcement.dto.ts`:

```ts
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsISO8601, IsOptional, IsString, Length, Matches } from 'class-validator';
import { AnnouncementStatus } from '../entities/announcement.entity';

export const ANNOUNCEMENT_STATUSES: AnnouncementStatus[] = ['DRAFT', 'SCHEDULED', 'SENT'];

export class CreateAnnouncementDto {
  @ApiProperty({ example: 'Bảo trì hệ thống' })
  @IsString()
  @Length(1, 200)
  title: string;

  @ApiProperty({ example: 'Hệ thống sẽ bảo trì lúc 2h sáng ngày mai.' })
  @IsString()
  @Length(1, 2000)
  body: string;
}

export class UpdateAnnouncementDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 200)
  title?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Length(1, 2000)
  body?: string;
}

export class ScheduleAnnouncementDto {
  @ApiProperty({ example: '2026-11-13T02:00:00.000Z', description: 'ISO 8601 có múi giờ (Z hoặc ±hh:mm)' })
  @IsISO8601({ strict: true })
  @Matches(/(?:Z|[+-]\d{2}:\d{2})$/i, { message: 'sendAt phải có múi giờ' })
  sendAt: string;
}

export class ListAnnouncementsQueryDto {
  @ApiProperty({ enum: ANNOUNCEMENT_STATUSES })
  @IsIn(ANNOUNCEMENT_STATUSES)
  status: AnnouncementStatus;
}

export class AnnouncementResponseDto {
  @ApiProperty() id: string;
  @ApiProperty() title: string;
  @ApiProperty() body: string;
  @ApiProperty({ enum: ANNOUNCEMENT_STATUSES }) status: AnnouncementStatus;
  @ApiProperty({ nullable: true }) sendAt: string | null;
  @ApiProperty({ nullable: true }) sentAt: string | null;
  @ApiProperty({ nullable: true, description: 'Số tin FCM nhận để gửi đi; null = đang gửi hoặc bị ngắt' })
  pushedCount: number | null;
  @ApiProperty({ nullable: true }) failedCount: number | null;
  @ApiProperty() createdAt: string;
  @ApiProperty() updatedAt: string;
}
```

- [ ] **Step 5: Test DTO hỏng** — `announcement.dto.spec.ts`:

```ts
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { CreateAnnouncementDto, ListAnnouncementsQueryDto, ScheduleAnnouncementDto } from './dto/announcement.dto';

const errorsOf = <T extends object>(cls: new () => T, body: object) => validate(plainToInstance(cls, body));

describe('DTO thông báo hệ thống', () => {
  it('tạo: bắt buộc tiêu đề 1–200 và nội dung 1–2.000', async () => {
    expect(await errorsOf(CreateAnnouncementDto, { title: 'A', body: 'B' })).toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: '', body: 'B' })).not.toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: 'x'.repeat(201), body: 'B' })).not.toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: 'A', body: 'x'.repeat(2001) })).not.toHaveLength(0);
  });

  it.each(['2026-11-13T02:00:00.000Z', '2026-11-13T09:00:00+07:00'])('hẹn giờ: nhận %s', async (sendAt) => {
    expect(await errorsOf(ScheduleAnnouncementDto, { sendAt })).toHaveLength(0);
  });

  it.each(['2026-11-13T09:00:00', 'ngày mai', ''])('hẹn giờ: từ chối %p (thiếu múi giờ / không phải ISO)', async (sendAt) => {
    expect(await errorsOf(ScheduleAnnouncementDto, { sendAt })).not.toHaveLength(0);
  });

  it('lọc: chỉ nhận ba trạng thái', async () => {
    expect(await errorsOf(ListAnnouncementsQueryDto, { status: 'SENT' })).toHaveLength(0);
    expect(await errorsOf(ListAnnouncementsQueryDto, { status: 'CANCELLED' })).not.toHaveLength(0);
  });
});
```

Run: `cd backend && npx jest src/modules/notifications/announcement.dto.spec.ts`
Expected: PASS (DTO đã viết ở Step 4 — test này khoá hành vi validation).

- [ ] **Step 6: Viết test tích hợp hỏng** — `announcements.integration.spec.ts`:

```ts
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { seedUser } from 'src/test-support/notification-fixtures';
import { AnnouncementsService } from './announcements.service';
import { PushAdapter } from './channels/push.adapter';

/** Bắt lỗi nghiệp vụ để so mã — BusinessException mang `errorCode` công khai. */
const codeOf = async (promise: Promise<unknown>) => {
  try {
    await promise;
  } catch (error) {
    return (error as { errorCode?: string }).errorCode;
  }
  throw new Error('mong đợi lỗi nhưng thành công');
};

const inMinutes = (m: number) => new Date(Date.now() + m * 60_000).toISOString();

describe('AnnouncementsService — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: AnnouncementsService;
  let adminId: string;
  const push = { isReady: () => true, sendToTokens: jest.fn() };

  const clean = () =>
    ds.query(
      `DELETE FROM announcements WHERE created_by IN (SELECT id FROM users WHERE email LIKE '%@test.local')`
    );

  beforeAll(async () => {
    jest.spyOn(AnnouncementsService.prototype, 'onModuleInit').mockImplementation(() => undefined);
    moduleRef = await createIntegrationModule({
      providers: [AnnouncementsService, { provide: PushAdapter, useValue: push }]
    });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(AnnouncementsService);
    adminId = await seedUser(ds);
    await clean();
  });

  afterAll(async () => {
    await clean();
    await ds.query(`DELETE FROM notifications WHERE type = 'SYSTEM_ANNOUNCEMENT' AND title LIKE '[TEST]%'`);
    await moduleRef.close();
  });

  describe('vòng đời nháp / hẹn giờ', () => {
    it('tạo → DRAFT, nằm trong danh sách nháp', async () => {
      const a = await service.create(adminId, { title: '[TEST] nháp', body: 'b' });

      expect(a).toMatchObject({ status: 'DRAFT', sendAt: null, pushedCount: null });
      expect((await service.list('DRAFT')).map((x) => x.id)).toContain(a.id);
    });

    it('sửa nháp đổi đúng trường được gửi, giữ trường còn lại', async () => {
      const a = await service.create(adminId, { title: '[TEST] cũ', body: 'giữ nguyên' });

      const b = await service.update(a.id, { title: '[TEST] mới' });

      expect(b).toMatchObject({ title: '[TEST] mới', body: 'giữ nguyên', status: 'DRAFT' });
    });

    it('hẹn giờ ở quá khứ → 400 ANNOUNCEMENT_SEND_AT_PAST', async () => {
      const a = await service.create(adminId, { title: '[TEST] quá khứ', body: 'b' });

      expect(await codeOf(service.schedule(a.id, inMinutes(-1)))).toBe('ANNOUNCEMENT_SEND_AT_PAST');
    });

    it('hẹn giờ → SCHEDULED có sendAt; đổi giờ được; bỏ hẹn → DRAFT, sendAt null', async () => {
      const a = await service.create(adminId, { title: '[TEST] hẹn', body: 'b' });

      const scheduled = await service.schedule(a.id, inMinutes(60));
      expect(scheduled.status).toBe('SCHEDULED');
      expect((await service.list('SCHEDULED')).map((x) => x.id)).toContain(a.id);

      const moved = await service.schedule(a.id, inMinutes(120));
      expect(new Date(moved.sendAt!).getTime()).toBeGreaterThan(new Date(scheduled.sendAt!).getTime());

      const back = await service.unschedule(a.id);
      expect(back).toMatchObject({ status: 'DRAFT', sendAt: null });
    });

    it('bỏ hẹn một nháp → 409 ANNOUNCEMENT_INVALID_STATE', async () => {
      const a = await service.create(adminId, { title: '[TEST] nháp', body: 'b' });

      expect(await codeOf(service.unschedule(a.id))).toBe('ANNOUNCEMENT_INVALID_STATE');
    });

    it('xoá: thông báo đã hẹn → 409 INVALID_STATE; nháp → xoá được; xoá lại → 404', async () => {
      const a = await service.create(adminId, { title: '[TEST] xoá', body: 'b' });
      await service.schedule(a.id, inMinutes(60));
      expect(await codeOf(service.remove(a.id))).toBe('ANNOUNCEMENT_INVALID_STATE');

      await service.unschedule(a.id);
      await service.remove(a.id);

      expect(await codeOf(service.remove(a.id))).toBe('ANNOUNCEMENT_NOT_FOUND');
    });

    it('id lạ → 404 ANNOUNCEMENT_NOT_FOUND', async () => {
      expect(await codeOf(service.update('00000000-0000-0000-0000-000000000000', { title: 'x' }))).toBe(
        'ANNOUNCEMENT_NOT_FOUND'
      );
    });

    it('đã gửi → sửa / hẹn / xoá đều 409 ANNOUNCEMENT_ALREADY_SENT', async () => {
      const a = await service.create(adminId, { title: '[TEST] đã gửi', body: 'b' });
      await ds.query(`UPDATE announcements SET status = 'SENT', sent_at = now() WHERE id = $1`, [a.id]);

      expect(await codeOf(service.update(a.id, { title: 'x' }))).toBe('ANNOUNCEMENT_ALREADY_SENT');
      expect(await codeOf(service.schedule(a.id, inMinutes(60)))).toBe('ANNOUNCEMENT_ALREADY_SENT');
      expect(await codeOf(service.remove(a.id))).toBe('ANNOUNCEMENT_ALREADY_SENT');
    });
  });
});
```

- [ ] **Step 7: Chạy, xác nhận hỏng**

Run: `cd backend && npm run test:integration -- announcements.integration.spec.ts`
Expected: FAIL — không tìm thấy module `./announcements.service`. (Global setup chạy migration mới lên DB trước.)

- [ ] **Step 8: Cài đặt** — `announcements.service.ts`:

```ts
import { HttpStatus, Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { PushAdapter } from './channels/push.adapter';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import { AnnouncementResponseDto, CreateAnnouncementDto, UpdateAnnouncementDto } from './dto/announcement.dto';
import { AnnouncementEntity, AnnouncementStatus } from './entities/announcement.entity';
import { NotificationsService } from './notifications.service';

const LIST_LIMIT = 50;

const ORDER = {
  DRAFT: { updatedAt: 'DESC' },
  SCHEDULED: { sendAt: 'ASC' },
  SENT: { sentAt: 'DESC' }
} as const;

const toDto = (a: AnnouncementEntity): AnnouncementResponseDto => ({
  id: a.id,
  title: a.title,
  body: a.body,
  status: a.status,
  sendAt: a.sendAt?.toISOString() ?? null,
  sentAt: a.sentAt?.toISOString() ?? null,
  pushedCount: a.pushedCount ?? null,
  failedCount: a.failedCount ?? null,
  createdAt: a.createdAt.toISOString(),
  updatedAt: a.updatedAt.toISOString()
});

/**
 * Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12). MỌI chuyển trạng thái là MỘT câu `UPDATE`
 * có điều kiện trạng thái trong `WHERE` (spec Mục 6.1) — không bao giờ "đọc rồi mới quyết". Không bọc
 * `@Transactional()`: câu nhận việc phải commit trước khi gửi (Mục 6.3).
 */
@Injectable()
export class AnnouncementsService implements OnModuleInit {
  private readonly logger = new Logger(AnnouncementsService.name);

  constructor(
    @InjectRepository(AnnouncementEntity) private readonly repo: Repository<AnnouncementEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly notifications: NotificationsService,
    private readonly push: PushAdapter
  ) {}

  onModuleInit(): void {
    // Task 4 thay bằng lượt gửi bù sau khi server thức dậy.
  }

  async list(status: AnnouncementStatus): Promise<AnnouncementResponseDto[]> {
    const rows = await this.repo.find({ where: { status }, order: ORDER[status], take: LIST_LIMIT });
    return rows.map(toDto);
  }

  async create(userId: string, dto: CreateAnnouncementDto): Promise<AnnouncementResponseDto> {
    const saved = await this.repo.save(
      this.repo.create({ title: dto.title, body: dto.body, status: 'DRAFT', createdBy: userId })
    );
    return this.toDtoById(saved.id);
  }

  async update(id: string, dto: UpdateAnnouncementDto): Promise<AnnouncementResponseDto> {
    await this.transition(id, ['DRAFT', 'SCHEDULED'], `title = COALESCE($3, title), body = COALESCE($4, body)`, [
      dto.title ?? null,
      dto.body ?? null
    ]);
    return this.toDtoById(id);
  }

  async remove(id: string): Promise<void> {
    const [rows] = await this.ds.query<[{ id: string }[], number]>(
      `DELETE FROM announcements WHERE id = $1 AND status = 'DRAFT' RETURNING id`,
      [id]
    );
    if (rows.length === 0) throw await this.rejection(id);
  }

  async schedule(id: string, sendAtIso: string): Promise<AnnouncementResponseDto> {
    const sendAt = new Date(sendAtIso);
    if (sendAt.getTime() <= Date.now()) {
      throw new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_SEND_AT_PAST,
        'Giờ hẹn phải ở tương lai — muốn gửi luôn thì bấm "Gửi ngay"'
      );
    }
    await this.transition(id, ['DRAFT', 'SCHEDULED'], `status = 'SCHEDULED', send_at = $3`, [sendAt]);
    return this.toDtoById(id);
  }

  async unschedule(id: string): Promise<AnnouncementResponseDto> {
    await this.transition(id, ['SCHEDULED'], `status = 'DRAFT', send_at = NULL`);
    return this.toDtoById(id);
  }

  /**
   * Một câu UPDATE có điều kiện trạng thái. `set` chỉ là hằng chuỗi trong file này — không bao giờ ghép
   * dữ liệu người dùng vào; dữ liệu đi qua `params` ($3, $4…).
   */
  private async transition(id: string, allowed: AnnouncementStatus[], set: string, params: unknown[] = []) {
    const [rows] = await this.ds.query<[{ id: string }[], number]>(
      `UPDATE announcements SET ${set}, updated_at = now()
       WHERE id = $1 AND status = ANY($2::text[]) RETURNING id`,
      [id, allowed, ...params]
    );
    if (rows.length === 0) throw await this.rejection(id);
  }

  /** UPDATE trả 0 dòng → đọc lại CHỈ để chọn mã lỗi (spec Mục 6.2), không quyết định gì khác. */
  private async rejection(id: string): Promise<BusinessException> {
    const row = await this.repo.findOne({ where: { id }, select: { id: true, status: true } });
    if (!row) {
      return new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_NOT_FOUND,
        'Không tìm thấy thông báo',
        HttpStatus.NOT_FOUND
      );
    }
    if (row.status === 'SENT') {
      return new BusinessException(
        NotificationErrorCode.ANNOUNCEMENT_ALREADY_SENT,
        'Thông báo này đã được gửi (có thể vừa gửi theo lịch)',
        HttpStatus.CONFLICT
      );
    }
    return new BusinessException(
      NotificationErrorCode.ANNOUNCEMENT_INVALID_STATE,
      row.status === 'SCHEDULED' ? 'Thông báo đang hẹn giờ — bỏ hẹn trước khi xoá' : 'Thông báo chưa được hẹn giờ',
      HttpStatus.CONFLICT
    );
  }

  private async toDtoById(id: string): Promise<AnnouncementResponseDto> {
    return toDto(await this.repo.findOneByOrFail({ id }));
  }
}
```

- [ ] **Step 9: Chạy, xác nhận qua**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npm run test:integration -- announcements.integration.spec.ts`
Expected: tsc sạch; PASS 8 test.

- [ ] **Step 10: Commit** — hỏi người dùng trước. Gợi ý: `feat(notifications): bảng announcements và vòng đời nháp / hẹn giờ`.

---

### Task 4: Gửi — `sendNow`, cron `sendDue`, `deliver` đẩy thẳng

**Files:**
- Modify: `backend/src/modules/notifications/announcements.service.ts`
- Test: `backend/src/modules/notifications/announcements.integration.spec.ts`

**Interfaces:**
- Consumes: `NotificationsService.broadcast(title, body, onChunk)`, `InboxRow` (Task 2); `PushAdapter.isReady()`, `PushAdapter.sendToTokens(messages)` → `PushBatchResult` (Task 1); `ttlMsOf('SYSTEM_ANNOUNCEMENT')` từ `constants/notification-type.constant`.
- Produces:
  ```ts
  AnnouncementsService.sendNow(id: string): Promise<AnnouncementResponseDto>   // trả ngay, gửi chạy nền
  AnnouncementsService.sendDue(ids?: string[]): Promise<void>                  // cron; ids chỉ để test giới hạn phạm vi
  AnnouncementsService.deliver(a: { id: string; title: string; body: string }): Promise<void>  // không bao giờ ném
  ```

- [ ] **Step 1: Viết test hỏng** — thêm vào `announcements.integration.spec.ts`, cạnh `describe('vòng đời…')`. Thêm import đầu file:

```ts
import { randomUUID } from 'node:crypto';
import { eventually } from 'src/test-support/integration-module';
import { seedToken } from 'src/test-support/notification-fixtures';
import { PushMessage } from './channels/push.adapter';
```

```ts
  /** Đưa một thông báo về trạng thái đã hẹn và ĐÃ QUÁ GIỜ, bỏ qua kiểm "phải ở tương lai". */
  const dueNow = async (title: string) => {
    const a = await service.create(adminId, { title, body: 'b' });
    await ds.query(
      `UPDATE announcements SET status = 'SCHEDULED', send_at = now() - interval '1 second' WHERE id = $1`,
      [a.id]
    );
    return a.id;
  };

  describe('chống gửi trùng (spec Mục 6)', () => {
    let deliver: jest.SpyInstance;

    beforeEach(() => {
      // Đo SỐ LẦN gửi, không gửi thật tới cả DB — cuộc đua nằm ở câu nhận việc, không ở broadcast.
      deliver = jest.spyOn(service, 'deliver').mockResolvedValue();
    });

    afterEach(() => deliver.mockRestore());

    it('"Gửi ngay" đua với cron → đúng một bên gửi, bên thua nhận 409 hoặc bỏ qua', async () => {
      for (let round = 0; round < 10; round++) {
        const id = await dueNow(`[TEST] đua ${round}`);
        deliver.mockClear();

        const [now] = await Promise.allSettled([service.sendNow(id), service.sendDue([id])]);

        expect(deliver).toHaveBeenCalledTimes(1);
        expect(deliver.mock.calls[0][0]).toMatchObject({ id, title: `[TEST] đua ${round}` });
        if (now.status === 'rejected') {
          expect(now.reason).toMatchObject({ errorCode: 'ANNOUNCEMENT_ALREADY_SENT' });
        }
      }
    });

    it('hai lần "Gửi ngay" song song → một thành công, một 409, gửi một lần', async () => {
      const a = await service.create(adminId, { title: '[TEST] bấm hai lần', body: 'b' });

      const results = await Promise.allSettled([service.sendNow(a.id), service.sendNow(a.id)]);

      expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
      expect(results.find((r) => r.status === 'rejected')).toMatchObject({
        reason: { errorCode: 'ANNOUNCEMENT_ALREADY_SENT' }
      });
      expect(deliver).toHaveBeenCalledTimes(1);
    });

    it('sửa đua với cron → nội dung gửi đi khớp đúng một phiên bản; sửa thua thì 409', async () => {
      for (let round = 0; round < 10; round++) {
        const id = await dueNow('[TEST] bản cũ');
        deliver.mockClear();

        const [edit] = await Promise.allSettled([service.update(id, { title: '[TEST] bản mới' }), service.sendDue([id])]);

        expect(deliver).toHaveBeenCalledTimes(1);
        const sentTitle = (deliver.mock.calls[0][0] as { title: string }).title;
        const [{ title: storedTitle }] = await ds.query<{ title: string }[]>(
          `SELECT title FROM announcements WHERE id = $1`,
          [id]
        );
        expect(storedTitle).toBe(sentTitle);
        if (edit.status === 'fulfilled') expect(sentTitle).toBe('[TEST] bản mới');
        else {
          expect(edit.reason).toMatchObject({ errorCode: 'ANNOUNCEMENT_ALREADY_SENT' });
          expect(sentTitle).toBe('[TEST] bản cũ');
        }
      }
    });

    it('cron không gửi nháp và không gửi thông báo chưa tới giờ', async () => {
      const draft = await service.create(adminId, { title: '[TEST] nháp', body: 'b' });
      const later = await service.create(adminId, { title: '[TEST] để sau', body: 'b' });
      await service.schedule(later.id, inMinutes(60));

      await service.sendDue([draft.id, later.id]);

      expect(deliver).not.toHaveBeenCalled();
    });

    it('bỏ hẹn rồi thì cron không gửi nữa', async () => {
      const id = await dueNow('[TEST] bỏ hẹn');
      await service.unschedule(id);

      await service.sendDue([id]);

      expect(deliver).not.toHaveBeenCalled();
    });
  });

  describe('deliver — đẩy thẳng và đếm (spec Mục 4.1)', () => {
    it('ghi hộp thư mọi người, đẩy theo token, lưu số đếm một lần, không tạo delivery', async () => {
      const [ok, dead, bad, optedOut] = await Promise.all([seedUser(ds), seedUser(ds), seedUser(ds), seedUser(ds)]);
      const tok = { ok: `ok-${randomUUID()}`, dead: `dead-${randomUUID()}`, bad: `bad-${randomUUID()}`, off: `off-${randomUUID()}` };
      await seedToken(ds, ok, tok.ok);
      await seedToken(ds, dead, tok.dead);
      await seedToken(ds, bad, tok.bad);
      await seedToken(ds, optedOut, tok.off);
      await ds.query(
        `INSERT INTO notification_preferences (user_id, channel_key, type, enabled) VALUES ($1, 'PUSH', 'SYSTEM_ANNOUNCEMENT', false)`,
        [optedOut]
      );

      const sent: PushMessage[] = [];
      const totals = { success: 0, failure: 0 };
      push.sendToTokens.mockImplementation((messages: PushMessage[]) => {
        sent.push(...messages);
        const dead = messages.filter((m) => m.token.startsWith('dead-')).map((m) => m.token);
        const bad = messages.filter((m) => m.token.startsWith('bad-')).length;
        const failure = dead.length + bad;
        totals.success += messages.length - failure;
        totals.failure += failure;
        return Promise.resolve({
          success: messages.length - failure,
          failure,
          deadTokens: dead,
          errorCodes: bad > 0 ? new Map([['messaging/mismatched-credential', bad]]) : new Map()
        });
      });

      const a = await service.create(adminId, { title: '[TEST] đếm push', body: 'b' });
      await service.sendNow(a.id);
      await eventually(async () => {
        const [row] = await ds.query<{ pushed_count: number | null }[]>(
          `SELECT pushed_count FROM announcements WHERE id = $1`,
          [a.id]
        );
        expect(row.pushed_count).not.toBeNull();
      }, 110_000);

      const [row] = await ds.query<{ pushed_count: number; failed_count: number }[]>(
        `SELECT pushed_count, failed_count FROM announcements WHERE id = $1`,
        [a.id]
      );
      expect(row).toEqual({ pushed_count: totals.success, failed_count: totals.failure });

      const tokens = sent.map((m) => m.token);
      expect(tokens).toEqual(expect.arrayContaining([tok.ok, tok.dead, tok.bad]));
      expect(tokens).not.toContain(tok.off);

      const [okInbox] = await ds.query<{ id: string }[]>(
        `SELECT id FROM notifications WHERE user_id = $1 AND title = '[TEST] đếm push'`,
        [ok]
      );
      expect(sent.find((m) => m.token === tok.ok)?.data).toEqual({ notificationId: okInbox.id });

      const [{ n: offInbox }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM notifications WHERE user_id = $1 AND title = '[TEST] đếm push'`,
        [optedOut]
      );
      expect(Number(offInbox)).toBe(1);

      const [{ n: deadLeft }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM device_tokens WHERE token = $1`,
        [tok.dead]
      );
      expect(Number(deadLeft)).toBe(0);

      const [{ n: deliveries }] = await ds.query<{ n: string }[]>(
        `SELECT count(*) AS n FROM notification_deliveries d JOIN notifications n ON n.id = d.notification_id
         WHERE n.title = '[TEST] đếm push'`
      );
      expect(Number(deliveries)).toBe(0);
    }, 120_000);
  });
```

Ghi chú: test `deliver` cần kênh `PUSH` đang bật trong `notification_channels` của DB. Nếu nó hỏng với `sent` rỗng, kiểm `SELECT enabled FROM notification_channels WHERE key = 'PUSH'` trước khi nghi code.

- [ ] **Step 2: Chạy, xác nhận hỏng**

Run: `cd backend && npm run test:integration -- announcements.integration.spec.ts`
Expected: FAIL — `service.deliver` / `sendNow` / `sendDue` không tồn tại.

- [ ] **Step 3: Cài đặt** — trong `announcements.service.ts`:

Thêm import:

```ts
import { Cron } from '@nestjs/schedule';
import { ttlMsOf } from './constants/notification-type.constant';
import { InboxRow } from './notifications.service';
```

Thêm hằng sau `ORDER`:

```ts
/** Token của một mẻ người nhận, trừ người đã tắt thông báo hệ thống ở kênh PUSH. */
const TOKENS_SQL = `
  SELECT t.user_id, t.token FROM device_tokens t
  WHERE t.user_id = ANY($1::uuid[])
    AND NOT EXISTS (
      SELECT 1 FROM notification_preferences p
      WHERE p.user_id = t.user_id AND p.channel_key = 'PUSH' AND p.type = 'SYSTEM_ANNOUNCEMENT' AND NOT p.enabled
    )
`;

interface Claimed {
  id: string;
  title: string;
  body: string;
}
```

Thay thân `onModuleInit()`:

```ts
  onModuleInit(): void {
    // Render free ngủ thì cron không chạy; thức dậy là gửi bù ngay những thông báo đã quá giờ.
    void this.sendDue();
  }
```

Thêm các phương thức (trước `transition`):

```ts
  /** Gửi ngay từ nháp hoặc từ thông báo đã hẹn. Trả lời ngay sau khi nhận việc; việc gửi chạy nền. */
  async sendNow(id: string): Promise<AnnouncementResponseDto> {
    const [rows] = await this.ds.query<[Claimed[], number]>(
      `UPDATE announcements SET status = 'SENT', sent_at = now(), send_at = NULL, updated_at = now()
       WHERE id = $1 AND status IN ('DRAFT', 'SCHEDULED')
       RETURNING id, title, body`,
      [id]
    );
    if (rows.length === 0) throw await this.rejection(id);
    void this.deliver(rows[0]);
    return this.toDtoById(id);
  }

  /**
   * Cron mỗi phút: nhận mọi thông báo đã tới giờ rồi gửi lần lượt. `ids` CHỈ để test giới hạn phạm vi trên
   * DB dùng chung — cron và onModuleInit luôn gọi không tham số. Không bao giờ ném.
   */
  @Cron('* * * * *', { name: 'announcements', waitForCompletion: true })
  async sendDue(ids?: string[]): Promise<void> {
    try {
      const [rows] = await this.ds.query<[Claimed[], number]>(
        `UPDATE announcements SET status = 'SENT', sent_at = now(), updated_at = now()
         WHERE status = 'SCHEDULED' AND send_at <= now() AND ($1::uuid[] IS NULL OR id = ANY($1::uuid[]))
         RETURNING id, title, body`,
        [ids ?? null]
      );
      for (const row of rows) await this.deliver(row);
    } catch (error) {
      this.logger.error('Quét thông báo hẹn giờ thất bại', error);
    }
  }

  /**
   * Gửi một thông báo ĐÃ NHẬN VIỆC: ghi hộp thư mọi người, đẩy thẳng qua FCM theo từng mẻ, rồi ghi số
   * đếm MỘT lần (spec Mục 4.1). Chỉ gọi với dòng vừa trả về từ câu nhận việc. Không bao giờ ném.
   */
  async deliver(a: Claimed): Promise<void> {
    const totals = { pushed: 0, failed: 0 };
    const errorCodes = new Map<string, number>();
    try {
      const pushOn = await this.pushEnabled();
      if (!pushOn) this.logger.warn(`Kênh PUSH đang tắt hoặc chưa cấu hình — thông báo ${a.id} chỉ vào hộp thư`);
      const ttlMs = ttlMsOf('SYSTEM_ANNOUNCEMENT');

      await this.notifications.broadcast(a.title, a.body, async (rows: InboxRow[]) => {
        if (!pushOn) return;
        const tokens = await this.ds.query<{ user_id: string; token: string }[]>(TOKENS_SQL, [
          rows.map((r) => r.userId)
        ]);
        if (tokens.length === 0) return;
        const inboxIdOf = new Map(rows.map((r) => [r.userId, r.id]));
        const result = await this.push.sendToTokens(
          tokens.map((t) => ({
            token: t.token,
            title: a.title,
            body: a.body,
            // App cần id dòng hộp thư của CHÍNH người nhận để bấm vào là đánh dấu đúng tin đã đọc.
            data: { notificationId: inboxIdOf.get(t.user_id) },
            ttlMs
          }))
        );
        totals.pushed += result.success;
        totals.failed += result.failure;
        for (const [code, n] of result.errorCodes) errorCodes.set(code, (errorCodes.get(code) ?? 0) + n);
        if (result.deadTokens.length > 0) {
          await this.ds.query(`DELETE FROM device_tokens WHERE token = ANY($1::text[])`, [result.deadTokens]);
        }
      });

      // Gộp theo mã: credential sai thì không được ghi hàng nghìn dòng log giống hệt nhau.
      for (const [code, n] of errorCodes) this.logger.error(`Đẩy thông báo hệ thống ${a.id} lỗi: ${code} (${n} tin)`);
      await this.ds.query(`UPDATE announcements SET pushed_count = $2, failed_count = $3 WHERE id = $1`, [
        a.id,
        totals.pushed,
        totals.failed
      ]);
    } catch (error) {
      // Số đếm để null → app hiện "Không có số liệu" (spec Mục 6.3). Không gửi lại: thà thiếu còn hơn trùng.
      this.logger.error(`Gửi thông báo hệ thống ${a.id} thất bại`, error);
    }
  }

  private async pushEnabled(): Promise<boolean> {
    if (!this.push.isReady()) return false;
    const [row] = await this.ds.query<{ enabled: boolean }[]>(
      `SELECT enabled FROM notification_channels WHERE key = 'PUSH'`
    );
    return row?.enabled === true;
  }
```

`data.notificationId` có kiểu `string | undefined` từ `Map.get`; mọi `t.user_id` đều nằm trong `rows` vì `TOKENS_SQL` lọc theo đúng các id đó — viết `inboxIdOf.get(t.user_id)!` nếu tsc báo lỗi kiểu.

- [ ] **Step 4: Chạy, xác nhận qua**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npm run test:integration -- announcements.integration.spec.ts`
Expected: PASS toàn bộ (8 + 6 test).

- [ ] **Step 5: Commit** — hỏi người dùng trước. Gợi ý: `feat(notifications): gửi thông báo hệ thống — gửi ngay, cron hẹn giờ, đẩy thẳng và đếm`.

---

### Task 5: Controller admin + đăng ký module

**Files:**
- Create: `backend/src/modules/notifications/admin-announcements.controller.ts`
- Modify: `backend/src/modules/notifications/notifications.module.ts`

**Interfaces:**
- Consumes: toàn bộ `AnnouncementsService` (Task 3, 4); `CurrentUser` decorator (`../auth/decorators/current-user.decorator`), `UserEntity`.
- Produces: 7 endpoint theo spec Mục 5 (đường dẫn dưới tiền tố `/admin/announcements`).

- [ ] **Step 1: Controller** — `admin-announcements.controller.ts`:

```ts
import { Body, Controller, Delete, Get, HttpCode, Param, ParseUUIDPipe, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { AdminGuard } from '../admin/guards/admin.guard';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AnnouncementsService } from './announcements.service';
import {
  AnnouncementResponseDto,
  CreateAnnouncementDto,
  ListAnnouncementsQueryDto,
  ScheduleAnnouncementDto,
  UpdateAnnouncementDto
} from './dto/announcement.dto';

const ID = { name: 'id', type: String };

/** Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12 Mục 5). */
@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/announcements')
export class AdminAnnouncementsController {
  constructor(private readonly announcements: AnnouncementsService) {}

  @Get()
  @SwaggerDoc({ summary: 'Danh sách theo trạng thái, tối đa 50 (admin)', responseType: AnnouncementResponseDto, isArray: true })
  list(@Query() query: ListAnnouncementsQueryDto) {
    return this.announcements.list(query.status);
  }

  @Post()
  @SwaggerDoc({ summary: 'Tạo nháp (admin)', bodyType: CreateAnnouncementDto, responseType: AnnouncementResponseDto, status: 201 })
  create(@CurrentUser() user: UserEntity, @Body() dto: CreateAnnouncementDto) {
    return this.announcements.create(user.id, dto);
  }

  @Patch(':id')
  @SwaggerDoc({
    summary: 'Sửa tiêu đề / nội dung khi còn nháp hoặc đã hẹn — đã gửi thì 409 (admin)',
    bodyType: UpdateAnnouncementDto,
    responseType: AnnouncementResponseDto,
    params: [ID]
  })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateAnnouncementDto) {
    return this.announcements.update(id, dto);
  }

  @Delete(':id')
  @HttpCode(204)
  @SwaggerDoc({ summary: 'Xoá nháp — đã hẹn thì bỏ hẹn trước (admin)', status: 204, params: [ID] })
  remove(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.remove(id);
  }

  @Post(':id/schedule')
  @HttpCode(200)
  @SwaggerDoc({
    summary: 'Hẹn / đổi giờ gửi — giờ ở quá khứ thì 400 ANNOUNCEMENT_SEND_AT_PAST (admin)',
    bodyType: ScheduleAnnouncementDto,
    responseType: AnnouncementResponseDto,
    params: [ID]
  })
  schedule(@Param('id', ParseUUIDPipe) id: string, @Body() dto: ScheduleAnnouncementDto) {
    return this.announcements.schedule(id, dto.sendAt);
  }

  @Post(':id/unschedule')
  @HttpCode(200)
  @SwaggerDoc({ summary: 'Bỏ hẹn, về nháp (admin)', responseType: AnnouncementResponseDto, params: [ID] })
  unschedule(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.unschedule(id);
  }

  /** 202: đã nhận việc, việc ghi hộp thư + đẩy chạy nền; số đếm có sau (spec Mục 5). */
  @Post(':id/send')
  @HttpCode(202)
  @SwaggerDoc({
    summary: 'Gửi ngay — đã gửi (kể cả vừa gửi theo lịch) thì 409 ANNOUNCEMENT_ALREADY_SENT (admin)',
    responseType: AnnouncementResponseDto,
    status: 202,
    params: [ID]
  })
  send(@Param('id', ParseUUIDPipe) id: string) {
    return this.announcements.sendNow(id);
  }
}
```

- [ ] **Step 2: Module** — `notifications.module.ts`: thêm `AnnouncementEntity` vào `TypeOrmModule.forFeature([...])`, `AdminAnnouncementsController` vào `controllers`, `AnnouncementsService` vào `providers` (kèm import ba file).

- [ ] **Step 3: Kiểm toàn bộ backend**

Run: `cd backend && npx tsc --noEmit -p tsconfig.json && npx jest && npm run lint`
Expected: tsc sạch; toàn bộ unit test PASS; lint không lỗi mới. (Nếu script `lint` không tồn tại, bỏ phần đó.)

- [ ] **Step 4: Thử bằng tay trên server dev** (tuỳ chọn, nếu đang chạy `npm run start:dev`): mở Swagger `/docs` (hoặc đường dẫn Swagger của dự án), kiểm có 7 endpoint `admin/announcements` và **không** còn `POST /admin/notifications/broadcast`.

- [ ] **Step 5: Commit** — hỏi người dùng trước. Gợi ý: `feat(notifications): API admin cho thông báo hệ thống`.

---

### Task 6: Mobile — model và API

**Files:**
- Create: `mobile/lib/features/admin/data/announcements_api.dart`
- Create: `mobile/test/features/admin/announcements_api_test.dart`
- Create: `mobile/test/support/announcement_fakes.dart`
- Modify: `mobile/lib/features/notifications/data/notifications_api.dart` (xoá `broadcast`)
- Modify: `mobile/lib/features/notifications/domain/notification_models.dart` (xoá `BroadcastResult`)
- Modify: `mobile/test/support/notification_fakes.dart` (xoá `broadcastResult`, `broadcasts`, `broadcast()`)
- Modify: `mobile/test/features/notifications/notifications_api_test.dart` (xoá test `broadcast …`)

**Interfaces:**
- Produces:
  ```dart
  enum AnnouncementStatus { draft, scheduled, sent }  // .wire ('DRAFT'…), .label ('Nháp'…)
  class Announcement { id, title, body, status, sendAt?, sentAt?, pushedCount?, failedCount?, updatedAt }
  String sentSummary(Announcement a, DateTime now)
  class AnnouncementsApi {
    Future<List<Announcement>> list(AnnouncementStatus status);
    Future<Announcement> create({required String title, required String body});
    Future<Announcement> update(String id, {required String title, required String body});
    Future<void> delete(String id);
    Future<Announcement> schedule(String id, DateTime sendAt);
    Future<Announcement> unschedule(String id);
    Future<Announcement> send(String id);
  }
  final announcementsApiProvider = Provider<AnnouncementsApi>(...)
  class FakeAnnouncementsApi implements AnnouncementsApi  // test/support
  ```

- [ ] **Step 1: Viết test hỏng** — `test/features/admin/announcements_api_test.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/data/announcements_api.dart';

Map<String, dynamic> _json({
  String status = 'DRAFT',
  String? sendAt,
  String? sentAt,
  int? pushed,
  int? failed,
}) =>
    {
      'id': 'a1',
      'title': 'Bảo trì',
      'body': 'Tối nay 2h',
      'status': status,
      'sendAt': sendAt,
      'sentAt': sentAt,
      'pushedCount': pushed,
      'failedCount': failed,
      'createdAt': '2026-11-12T01:00:00.000Z',
      'updatedAt': '2026-11-12T01:00:00.000Z',
    };

/// Dio giả: ghi lại request, trả [data] đã bọc `{ data: ... }` như backend thật.
Dio _dio(List<RequestOptions> sent, Object? data) {
  return Dio(BaseOptions(baseUrl: 'http://test'))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      sent.add(o);
      h.resolve(Response(requestOptions: o, statusCode: 200, data: {'data': data}));
    }));
}

void main() {
  group('AnnouncementsApi', () {
    test('list gửi status và đọc mảng', () async {
      final sent = <RequestOptions>[];
      final api = AnnouncementsApi(dio: _dio(sent, [_json()]));

      final items = await api.list(AnnouncementStatus.scheduled);

      expect(sent.single.path, '/admin/announcements');
      expect(sent.single.queryParameters, {'status': 'SCHEDULED'});
      expect(items.single.title, 'Bảo trì');
      expect(items.single.status, AnnouncementStatus.draft);
    });

    test('create / update / schedule / unschedule / send / delete gọi đúng đường dẫn', () async {
      final sent = <RequestOptions>[];
      final api = AnnouncementsApi(dio: _dio(sent, _json()));
      final at = DateTime.utc(2026, 11, 13, 2);

      await api.create(title: 'T', body: 'B');
      await api.update('a1', title: 'T2', body: 'B2');
      await api.schedule('a1', at);
      await api.unschedule('a1');
      await api.send('a1');
      await api.delete('a1');

      expect([for (final o in sent) '${o.method} ${o.path}'], [
        'POST /admin/announcements',
        'PATCH /admin/announcements/a1',
        'POST /admin/announcements/a1/schedule',
        'POST /admin/announcements/a1/unschedule',
        'POST /admin/announcements/a1/send',
        'DELETE /admin/announcements/a1',
      ]);
      expect(sent[0].data, {'title': 'T', 'body': 'B'});
      expect(sent[1].data, {'title': 'T2', 'body': 'B2'});
      expect(sent[2].data, {'sendAt': '2026-11-13T02:00:00.000Z'});
    });
  });

  group('sentSummary', () {
    final now = DateTime.utc(2026, 11, 12, 10);

    test('có số đếm → thành công và lỗi', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:00:00.000Z', pushed: 980, failed: 12));
      expect(sentSummary(a, now), 'Đẩy thành công 980 · Lỗi 12');
    });

    test('chưa có số, gửi chưa quá 10 phút → đang gửi', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:55:00.000Z'));
      expect(sentSummary(a, now), 'Đang gửi…');
    });

    test('chưa có số, quá 10 phút → gửi bị ngắt', () {
      final a = Announcement.fromJson(_json(status: 'SENT', sentAt: '2026-11-12T09:00:00.000Z'));
      expect(sentSummary(a, now), 'Không có số liệu (gửi bị ngắt)');
    });
  });
}
```

- [ ] **Step 2: Chạy, xác nhận hỏng**

Run: `cd mobile && flutter test -j 1 test/features/admin/announcements_api_test.dart`
Expected: FAIL — không tìm thấy `announcements_api.dart`.

- [ ] **Step 3: Cài đặt** — `lib/features/admin/data/announcements_api.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

enum AnnouncementStatus {
  draft('DRAFT', 'Nháp'),
  scheduled('SCHEDULED', 'Đã hẹn'),
  sent('SENT', 'Đã gửi');

  const AnnouncementStatus(this.wire, this.label);

  final String wire;
  final String label;

  static AnnouncementStatus fromWire(String value) => values.firstWhere((s) => s.wire == value);
}

/// Thông báo hệ thống do admin soạn (spec 2026-11-12).
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.status,
    required this.sendAt,
    required this.sentAt,
    required this.pushedCount,
    required this.failedCount,
    required this.updatedAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        status: AnnouncementStatus.fromWire(json['status'] as String),
        sendAt: _date(json['sendAt']),
        sentAt: _date(json['sentAt']),
        pushedCount: json['pushedCount'] as int?,
        failedCount: json['failedCount'] as int?,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String id;
  final String title;
  final String body;
  final AnnouncementStatus status;
  final DateTime? sendAt;
  final DateTime? sentAt;

  /// Số tin FCM nhận để gửi đi, chụp một lần lúc gửi. `null` = đang gửi hoặc bị ngắt.
  final int? pushedCount;
  final int? failedCount;
  final DateTime updatedAt;

  static DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);
}

/// Dòng số liệu của một thông báo đã gửi (spec Mục 6.3, Mục 8).
String sentSummary(Announcement a, DateTime now) {
  final pushed = a.pushedCount;
  if (pushed != null) return 'Đẩy thành công $pushed · Lỗi ${a.failedCount ?? 0}';
  final sentAt = a.sentAt;
  if (sentAt != null && now.difference(sentAt) < const Duration(minutes: 10)) return 'Đang gửi…';
  return 'Không có số liệu (gửi bị ngắt)';
}

class AnnouncementsApi {
  AnnouncementsApi({required Dio dio}) : _dio = dio;

  final Dio _dio;
  static const _base = '/admin/announcements';

  Future<List<Announcement>> list(AnnouncementStatus status) async {
    final response = await _dio.get<Map<String, dynamic>>(_base, queryParameters: {'status': status.wire});
    final data = response.data?['data'] as List<dynamic>? ?? const [];
    return [for (final e in data) Announcement.fromJson(e as Map<String, dynamic>)];
  }

  Future<Announcement> create({required String title, required String body}) =>
      _one(_dio.post<Map<String, dynamic>>(_base, data: {'title': title, 'body': body}));

  Future<Announcement> update(String id, {required String title, required String body}) =>
      _one(_dio.patch<Map<String, dynamic>>('$_base/$id', data: {'title': title, 'body': body}));

  Future<void> delete(String id) async {
    await _dio.delete<void>('$_base/$id');
  }

  Future<Announcement> schedule(String id, DateTime sendAt) => _one(
        _dio.post<Map<String, dynamic>>('$_base/$id/schedule', data: {'sendAt': sendAt.toUtc().toIso8601String()}),
      );

  Future<Announcement> unschedule(String id) => _one(_dio.post<Map<String, dynamic>>('$_base/$id/unschedule'));

  Future<Announcement> send(String id) => _one(_dio.post<Map<String, dynamic>>('$_base/$id/send'));

  Future<Announcement> _one(Future<Response<Map<String, dynamic>>> request) async {
    final response = await request;
    return Announcement.fromJson(response.data!['data'] as Map<String, dynamic>);
  }
}

final announcementsApiProvider = Provider<AnnouncementsApi>((ref) {
  return AnnouncementsApi(dio: ref.watch(dioProvider));
});
```

(Kiểm `dioProvider` đúng tên trong `core/network/dio_client.dart` — `bank_rules_admin_service.dart` dùng cùng file.)

- [ ] **Step 4: Fake cho test UI** — `test/support/announcement_fakes.dart`:

```dart
import 'package:group_expense/features/admin/data/announcements_api.dart';

Announcement announcement(
  String id, {
  AnnouncementStatus status = AnnouncementStatus.draft,
  String title = 'Bảo trì',
  String body = 'Tối nay 2h sáng',
  DateTime? sendAt,
  DateTime? sentAt,
  int? pushed,
  int? failed,
}) =>
    Announcement(
      id: id,
      title: title,
      body: body,
      status: status,
      sendAt: sendAt,
      sentAt: sentAt,
      pushedCount: pushed,
      failedCount: failed,
      updatedAt: DateTime(2026, 11, 12, 9),
    );

/// API giả: danh sách theo trạng thái cấu hình sẵn; ghi lại mọi lệnh ghi để kiểm.
class FakeAnnouncementsApi implements AnnouncementsApi {
  Map<AnnouncementStatus, List<Announcement>> byStatus = {for (final s in AnnouncementStatus.values) s: []};

  /// Khác null thì MỌI lệnh ghi ném lỗi này.
  Object? failWith;

  final calls = <String>[];
  DateTime? scheduledAt;

  void _maybeFail() {
    final error = failWith;
    if (error != null) throw error;
  }

  @override
  Future<List<Announcement>> list(AnnouncementStatus status) async => byStatus[status]!;

  @override
  Future<Announcement> create({required String title, required String body}) async {
    _maybeFail();
    calls.add('create $title|$body');
    return announcement('new', title: title, body: body);
  }

  @override
  Future<Announcement> update(String id, {required String title, required String body}) async {
    _maybeFail();
    calls.add('update $id $title|$body');
    return announcement(id, title: title, body: body);
  }

  @override
  Future<void> delete(String id) async {
    _maybeFail();
    calls.add('delete $id');
  }

  @override
  Future<Announcement> schedule(String id, DateTime sendAt) async {
    _maybeFail();
    calls.add('schedule $id');
    scheduledAt = sendAt;
    return announcement(id, status: AnnouncementStatus.scheduled, sendAt: sendAt);
  }

  @override
  Future<Announcement> unschedule(String id) async {
    _maybeFail();
    calls.add('unschedule $id');
    return announcement(id);
  }

  @override
  Future<Announcement> send(String id) async {
    _maybeFail();
    calls.add('send $id');
    return announcement(id, status: AnnouncementStatus.sent, sentAt: DateTime.now());
  }
}
```

- [ ] **Step 5: Gỡ đường broadcast cũ ở mobile**
  - `notifications_api.dart`: xoá phương thức `broadcast(...)` (dòng 62-69).
  - `notification_models.dart`: xoá class `BroadcastResult` (dòng 119-127).
  - `test/support/notification_fakes.dart`: xoá `broadcastResult`, `broadcasts`, và override `broadcast(...)`.
  - `test/features/notifications/notifications_api_test.dart`: xoá test `'broadcast gửi title/body và đọc số người nhận thật'`.
  - `admin_screen.dart` và `admin_screen_test.dart` còn tham chiếu — để Task 7 sửa; nhưng chạy `flutter analyze` sẽ báo lỗi ở hai file đó cho tới hết Task 7.

- [ ] **Step 6: Chạy, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/admin/announcements_api_test.dart test/features/notifications/notifications_api_test.dart`
Expected: PASS.

- [ ] **Step 7: Commit** — gộp với Task 7 (Task 6 đứng một mình làm `admin_screen.dart` không biên dịch). Không commit ở đây.

---

### Task 7: Mobile — màn danh sách, màn soạn, nối vào màn admin

**Files:**
- Create: `mobile/lib/features/admin/presentation/announcements_screen.dart`
- Create: `mobile/lib/features/admin/presentation/announcement_compose_screen.dart`
- Modify: `mobile/lib/features/admin/presentation/admin_screen.dart:225-329` (`_BroadcastCard`, `_BroadcastDialog`) và import
- Test: `mobile/test/features/admin/announcements_screen_test.dart` (mới)
- Test: `mobile/test/features/admin/admin_screen_test.dart:212-265` (thay các test broadcast)
- Modify: `docs/chuc-nang-he-thong.md` (mục CN-QT-04)

**Interfaces:**
- Consumes: `Announcement`, `AnnouncementStatus`, `sentSummary`, `AnnouncementsApi`, `announcementsApiProvider` (Task 6); `FakeAnnouncementsApi`, `announcement()` (test/support, Task 6); `AsyncValueView` (`core/widgets/async_value_view.dart`), `EmptyStateView` (`core/widgets/empty_state_view.dart`), `formatDateTimeForDisplay` (`core/format/formatters.dart`), `userMessage` (`core/error/app_failure.dart`), `ApiException` (`core/network/api_exception.dart`).
- Produces: `AnnouncementsScreen`, `AnnouncementComposeScreen({Announcement? announcement})` (pop `true` khi có thay đổi), `announcementsProvider` (family theo `AnnouncementStatus`).

- [ ] **Step 1: Viết test hỏng** — `test/features/admin/announcements_screen_test.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/network/api_exception.dart';
import 'package:group_expense/features/admin/data/announcements_api.dart';
import 'package:group_expense/features/admin/presentation/announcement_compose_screen.dart';
import 'package:group_expense/features/admin/presentation/announcements_screen.dart';

import '../../support/announcement_fakes.dart';

void main() {
  late FakeAnnouncementsApi api;

  setUp(() => api = FakeAnnouncementsApi());

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
      overrides: [announcementsApiProvider.overrideWithValue(api)],
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  /// Mở màn soạn từ một trang chủ giả, giữ lại kết quả pop để kiểm.
  Future<List<bool?>> pumpCompose(WidgetTester tester, [Announcement? a]) async {
    final popped = <bool?>[];
    await pump(
      tester,
      // Cần Scaffold ở trang chủ: SnackBar báo lỗi được hiện SAU khi màn soạn đã pop.
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => popped.add(await Navigator.of(context)
                .push<bool>(MaterialPageRoute(builder: (_) => AnnouncementComposeScreen(announcement: a)))),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    return popped;
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.widgetWithText(TextField, 'Tiêu đề'), 'Bảo trì');
    await tester.enterText(find.widgetWithText(TextField, 'Nội dung'), 'Tối nay 2h');
    await tester.pump();
  }

  group('AnnouncementsScreen', () {
    testWidgets('ba tab; tab Đã gửi hiện số đẩy', (tester) async {
      api.byStatus[AnnouncementStatus.draft] = [announcement('d1', title: 'Nháp A')];
      api.byStatus[AnnouncementStatus.sent] = [
        announcement('s1', title: 'Đã gửi B', status: AnnouncementStatus.sent, sentAt: DateTime(2026, 11, 1), pushed: 980, failed: 12),
      ];
      await pump(tester, const AnnouncementsScreen());

      expect(find.text('Nháp A'), findsOneWidget);
      await tester.tap(find.text('Đã gửi'));
      await tester.pumpAndSettle();
      expect(find.text('Đã gửi B'), findsOneWidget);
      expect(find.textContaining('Đẩy thành công 980 · Lỗi 12'), findsOneWidget);
    });

    testWidgets('tab trống hiện thông điệp', (tester) async {
      await pump(tester, const AnnouncementsScreen());
      expect(find.text('Chưa có thông báo nào'), findsOneWidget);
    });
  });

  group('AnnouncementComposeScreen', () {
    testWidgets('chưa nhập đủ thì ba nút bị khoá', (tester) async {
      await pumpCompose(tester);
      for (final label in ['Lưu nháp', 'Hẹn giờ…', 'Gửi ngay']) {
        final button = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
        expect(button.onPressed, isNull, reason: label);
      }
    });

    testWidgets('Lưu nháp → tạo rồi đóng màn với kết quả true', (tester) async {
      final popped = await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Lưu nháp'));
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h']);
      expect(popped, [true]);
    });

    testWidgets('Gửi ngay → hỏi xác nhận, đồng ý thì tạo rồi gửi', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Gửi ngay'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi tới tất cả người dùng?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h', 'send new']);
    });

    testWidgets('Gửi ngay → bấm Huỷ ở hộp xác nhận thì không gọi API', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Gửi ngay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();

      expect(api.calls, isEmpty);
    });

    testWidgets('Hẹn giờ… → chọn ngày giờ mặc định (1 giờ nữa) → lưu rồi hẹn', (tester) async {
      await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Hẹn giờ…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // date picker
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // time picker
      await tester.pumpAndSettle();

      expect(api.calls, ['create Bảo trì|Tối nay 2h', 'schedule new']);
      expect(api.scheduledAt!.isAfter(DateTime.now()), isTrue);
    });

    testWidgets('mở thông báo đã hẹn → hiện giờ hẹn, Bỏ hẹn gọi unschedule', (tester) async {
      await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.scheduled, sendAt: DateTime(2026, 12, 1, 8, 30)),
      );

      expect(find.textContaining('01/12/2026 08:30'), findsOneWidget);
      await tester.tap(find.text('Bỏ hẹn'));
      await tester.pumpAndSettle();

      expect(api.calls, ['unschedule a1']);
    });

    testWidgets('mở nháp → Xoá có xác nhận rồi gọi delete', (tester) async {
      await pumpCompose(tester, announcement('a1'));

      await tester.tap(find.byTooltip('Xoá nháp'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
      await tester.pumpAndSettle();

      expect(api.calls, ['delete a1']);
    });

    testWidgets('thông báo đã gửi → chỉ xem, không có nút thao tác', (tester) async {
      await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.sent, sentAt: DateTime(2026, 11, 1), pushed: 5, failed: 0),
      );

      expect(find.text('Gửi ngay'), findsNothing);
      expect(find.textContaining('Đẩy thành công 5 · Lỗi 0'), findsOneWidget);
    });

    testWidgets('409 (vừa gửi theo lịch) → báo lỗi và đóng màn để danh sách tải lại', (tester) async {
      api.failWith = DioException(
        requestOptions: RequestOptions(path: '/'),
        error: const ApiException(
          statusCode: 409,
          errorCode: 'ANNOUNCEMENT_ALREADY_SENT',
          message: 'Thông báo này đã được gửi (có thể vừa gửi theo lịch)',
        ),
      );
      final popped = await pumpCompose(
        tester,
        announcement('a1', status: AnnouncementStatus.scheduled, sendAt: DateTime(2026, 12, 1, 8, 30)),
      );

      await tester.tap(find.text('Bỏ hẹn'));
      await tester.pumpAndSettle();

      expect(find.text('Thông báo này đã được gửi (có thể vừa gửi theo lịch)'), findsOneWidget);
      expect(popped, [true]);
    });

    testWidgets('lỗi khác → giữ màn để thử lại', (tester) async {
      api.failWith = Exception('mất mạng');
      final popped = await pumpCompose(tester);
      await fill(tester);

      await tester.tap(find.text('Lưu nháp'));
      await tester.pumpAndSettle();

      expect(popped, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
```

- [ ] **Step 2: Chạy, xác nhận hỏng**

Run: `cd mobile && flutter test -j 1 test/features/admin/announcements_screen_test.dart`
Expected: FAIL — không tìm thấy hai file màn hình.

- [ ] **Step 3: Màn danh sách** — `lib/features/admin/presentation/announcements_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../data/announcements_api.dart';
import 'announcement_compose_screen.dart';

final announcementsProvider = FutureProvider.autoDispose.family<List<Announcement>, AnnouncementStatus>(
  (ref, status) => ref.watch(announcementsApiProvider).list(status),
);

/// Thông báo hệ thống (spec 2026-11-12 Mục 8): ba tab Nháp / Đã hẹn / Đã gửi.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, Announcement? a) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AnnouncementComposeScreen(announcement: a)),
    );
    // Một thao tác có thể chuyển thông báo giữa các tab — tải lại cả ba.
    if (changed == true) {
      for (final s in AnnouncementStatus.values) {
        ref.invalidate(announcementsProvider(s));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: AnnouncementStatus.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Thông báo hệ thống'),
          bottom: TabBar(tabs: [for (final s in AnnouncementStatus.values) Tab(text: s.label)]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _open(context, ref, null),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Soạn mới'),
        ),
        body: TabBarView(
          children: [
            for (final s in AnnouncementStatus.values) _AnnouncementList(status: s, onOpen: (a) => _open(context, ref, a)),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementList extends ConsumerWidget {
  const _AnnouncementList({required this.status, required this.onOpen});

  final AnnouncementStatus status;
  final ValueChanged<Announcement> onOpen;

  String _meta(Announcement a) => switch (a.status) {
        AnnouncementStatus.draft => 'Sửa lúc ${formatDateTimeForDisplay(a.updatedAt.toLocal())}',
        AnnouncementStatus.scheduled => 'Gửi lúc ${formatDateTimeForDisplay(a.sendAt!.toLocal())}',
        AnnouncementStatus.sent =>
          'Đã gửi lúc ${formatDateTimeForDisplay(a.sentAt!.toLocal())} · ${sentSummary(a, DateTime.now())}',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = announcementsProvider(status);
    return AsyncValueView<List<Announcement>>(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(message: 'Chưa có thông báo nào', icon: Icons.campaign_outlined);
        }
        return RefreshIndicator(
          onRefresh: () => ref.refresh(provider.future),
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 88), // chừa chỗ cho nút "Soạn mới"
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final a = items[index];
              return ListTile(
                title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${a.body}\n${_meta(a)}', maxLines: 2, overflow: TextOverflow.ellipsis),
                isThreeLine: true,
                onTap: () => onOpen(a),
              );
            },
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 4: Màn soạn** — `lib/features/admin/presentation/announcement_compose_screen.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/format/formatters.dart';
import '../../../core/network/api_exception.dart';
import '../data/announcements_api.dart';

/// Soạn / sửa / xem một thông báo hệ thống (spec 2026-11-12 Mục 8). Pop `true` khi có thay đổi.
class AnnouncementComposeScreen extends ConsumerStatefulWidget {
  const AnnouncementComposeScreen({super.key, this.announcement});

  final Announcement? announcement;

  @override
  ConsumerState<AnnouncementComposeScreen> createState() => _AnnouncementComposeScreenState();
}

class _AnnouncementComposeScreenState extends ConsumerState<AnnouncementComposeScreen> {
  late final _title = TextEditingController(text: widget.announcement?.title);
  late final _body = TextEditingController(text: widget.announcement?.body);
  late String? _id = widget.announcement?.id;
  bool _busy = false;

  AnnouncementStatus? get _status => widget.announcement?.status;
  bool get _readOnly => _status == AnnouncementStatus.sent;
  bool get _canAct => !_busy && _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;
  AnnouncementsApi get _api => ref.read(announcementsApiProvider);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  /// Lưu nội dung đang soạn; trả id. Chưa có id thì tạo nháp, có rồi thì sửa.
  Future<String> _save() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    final id = _id;
    if (id == null) {
      final created = await _api.create(title: title, body: body);
      _id = created.id;
      return created.id;
    }
    await _api.update(id, title: title, body: body);
    return id;
  }

  /// Chạy một thao tác: khoá nút từ cú bấm đầu, thành công thì đóng màn.
  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(error))));
      if (!mounted) return;
      // 409: trạng thái đã đổi ở nơi khác (vd. cron vừa gửi) — về danh sách để thấy trạng thái thật.
      if (_isConflict(error)) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
      }
    }
  }

  static bool _isConflict(Object error) =>
      error is DioException && error.error is ApiException && (error.error! as ApiException).statusCode == 409;

  Future<bool> _confirm(String title, String content, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  Future<DateTime?> _pickDateTime() async {
    final now = DateTime.now();
    final current = widget.announcement?.sendAt?.toLocal();
    final initial = current != null && current.isAfter(now) ? current : now.add(const Duration(hours: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  Future<void> _saveDraft() => _run(() async => _save(), 'Đã lưu nháp');

  Future<void> _schedule() async {
    final at = await _pickDateTime();
    if (at == null || !mounted) return;
    if (!at.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Giờ hẹn phải ở tương lai — muốn gửi luôn thì bấm "Gửi ngay"')),
      );
      return;
    }
    await _run(() async => _api.schedule(await _save(), at), 'Đã hẹn gửi lúc ${formatDateTimeForDisplay(at)}');
  }

  Future<void> _sendNow() async {
    final ok = await _confirm(
      'Gửi tới tất cả người dùng?',
      'Thông báo sẽ vào hộp thư của mọi người và được đẩy lên máy. Không thu hồi được.',
      'Gửi',
    );
    if (!ok) return;
    await _run(() async => _api.send(await _save()), 'Đang gửi thông báo tới người dùng');
  }

  Future<void> _unschedule() => _run(() => _api.unschedule(_id!), 'Đã bỏ hẹn — thông báo về Nháp');

  Future<void> _delete() async {
    if (!await _confirm('Xoá bản nháp?', 'Không khôi phục được.', 'Xoá')) return;
    await _run(() => _api.delete(_id!), 'Đã xoá nháp');
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.announcement;
    final sendAt = a?.sendAt;
    return Scaffold(
      appBar: AppBar(
        title: Text(a == null ? 'Soạn thông báo' : _readOnly ? 'Thông báo đã gửi' : 'Sửa thông báo'),
        actions: [
          if (_status == AnnouncementStatus.draft)
            IconButton(
              tooltip: 'Xoá nháp',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_status == AnnouncementStatus.scheduled && sendAt != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text('Đang hẹn gửi lúc ${formatDateTimeForDisplay(sendAt.toLocal())}'),
                trailing: TextButton(onPressed: _busy ? null : _unschedule, child: const Text('Bỏ hẹn')),
              ),
            ),
          if (_readOnly && a != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.send_outlined),
                title: Text('Đã gửi lúc ${formatDateTimeForDisplay(a.sentAt!.toLocal())}'),
                subtitle: Text(sentSummary(a, DateTime.now())),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            readOnly: _readOnly,
            decoration: const InputDecoration(labelText: 'Tiêu đề'),
            maxLength: 200,
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _body,
            readOnly: _readOnly,
            decoration: const InputDecoration(labelText: 'Nội dung'),
            maxLength: 2000,
            minLines: 4,
            maxLines: 10,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      bottomNavigationBar: _readOnly
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: _canAct ? _saveDraft : null, child: const Text('Lưu nháp'))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(onPressed: _canAct ? _schedule : null, child: const Text('Hẹn giờ…'))),
                    const SizedBox(width: 8),
                    Expanded(child: FilledButton(onPressed: _canAct ? _sendNow : null, child: const Text('Gửi ngay'))),
                  ],
                ),
              ),
            ),
    );
  }
}
```

- [ ] **Step 5: Chạy, xác nhận qua**

Run: `cd mobile && flutter test -j 1 test/features/admin/announcements_screen_test.dart`
Expected: PASS. Nếu test "Hẹn giờ…" không tìm thấy `'OK'`, in cây widget bằng `debugDumpApp()` để xem nhãn nút xác nhận của date/time picker theo locale mặc định của `MaterialApp`, rồi sửa nhãn trong test.

- [ ] **Step 6: Nối vào màn admin** — `admin_screen.dart`:

Thay `_BroadcastCard` (dòng 225-255) và xoá toàn bộ `_BroadcastDialog` + `_BroadcastDialogState` (dòng 257-329):

```dart
/// Thông báo hệ thống: nháp, hẹn giờ, gửi (spec 2026-11-12). Mở màn quản lý riêng.
class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.notifications_active_outlined),
        title: const Text('Đẩy thông báo'),
        subtitle: const Text('Soạn nháp, hẹn giờ hoặc gửi ngay tới mọi người dùng'),
        trailing: FilledButton(
          // Theme đặt minimumSize rộng vô hạn → trong trailing sẽ ép title còn 1 ký tự/dòng.
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: offline
              ? null
              : () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const AnnouncementsScreen())),
          child: const Text('Mở'),
        ),
      ),
    );
  }
}
```

Import: thêm `import 'announcements_screen.dart';`; xoá `import '../../notifications/data/notifications_api.dart';` và `import '../../notifications/domain/notification_models.dart';` nếu `flutter analyze` báo không còn dùng. Sửa doc comment của `AdminScreen` (dòng 38-39) bỏ câu `"Đẩy thông báo" còn là placeholder`.

- [ ] **Step 7: Sửa test màn admin** — `admin_screen_test.dart`: xoá 4 test `'đẩy thông báo: …'` (dòng 212-265) và thay bằng:

```dart
  testWidgets('đẩy thông báo: bấm Mở → vào màn Thông báo hệ thống', (tester) async {
    await pumpAdmin(tester);

    await tester.ensureVisible(find.text('Mở'));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();

    expect(find.text('Thông báo hệ thống'), findsOneWidget);
  });

  testWidgets('đẩy thông báo: mất mạng thì nút Mở bị khoá', (tester) async {
    await pumpAdmin(tester, offline: true);

    final open = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Mở'));
    expect(open.onPressed, isNull);
  });
```

Trong `pumpAdmin`, thêm `announcementsApiProvider.overrideWithValue(FakeAnnouncementsApi())` vào `overrides` (import `package:group_expense/features/admin/data/announcements_api.dart` và `../../support/announcement_fakes.dart`). Nếu `notificationsFake` / `notificationsApiProvider` không còn được dùng trong file, xoá cả biến, override và import tương ứng.

- [ ] **Step 8: Cập nhật tài liệu chức năng** — `docs/chuc-nang-he-thong.md`, mục `### CN-QT-04 · Đẩy thông báo hệ thống` (dòng 1042-1062), thay phần từ dòng **Màn hình** tới hết **Lưu ý**:

```markdown
| **Màn hình** | Quản trị → **Đẩy thông báo** → **Mở** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-11 |

**Mô tả**
Quản trị viên soạn thông báo tới mọi người dùng đang hoạt động (ví dụ bảo trì, tính năng mới): lưu nháp, hẹn giờ gửi, hoặc gửi ngay.

**Cách sử dụng**
1. Ở màn **Quản trị**, thẻ **Đẩy thông báo**, bấm **Mở** → màn **Thông báo hệ thống** có ba tab **Nháp / Đã hẹn / Đã gửi**.
2. Bấm **Soạn mới**, nhập **Tiêu đề** và **Nội dung**, rồi chọn:
   - **Lưu nháp** — để đó, mở lại sửa hoặc gửi sau.
   - **Hẹn giờ…** — chọn ngày và giờ; hệ thống tự gửi một lần khi tới giờ.
   - **Gửi ngay** — xác nhận *"Gửi tới tất cả người dùng?"* rồi gửi.
3. Mở lại một nháp để sửa hoặc **Xoá**; mở một thông báo đã hẹn để sửa, đổi giờ hoặc **Bỏ hẹn** (về Nháp).
4. Tab **Đã gửi** hiện *"Đẩy thành công N · Lỗi M"* cho mỗi đợt.

**Lưu ý**
- Hẹn giờ có thể trễ tới khoảng 1 phút; cần đúng khoảnh khắc thì soạn nháp trước rồi bấm **Gửi ngay**.
- Mọi người dùng nhận tin trong hộp thư. Số **đẩy thành công** đếm theo thiết bị đã nhận push (FCM chấp nhận), không gồm người chưa cài app hoặc đã tắt **Thông báo hệ thống**.
- Lỗi đẩy không tự gửi lại; chi tiết nằm trong log máy chủ.
- Không chọn nhóm người nhận, không lặp lại, không thu hồi được sau khi gửi.
- Ngoại tuyến thì nút **Mở** bị khóa.
```

- [ ] **Step 9: Kiểm toàn bộ mobile**

Run: `cd mobile && flutter analyze && flutter test -j 1`
Expected: không lỗi analyze; toàn bộ test PASS.

- [ ] **Step 10: Commit** — hỏi người dùng trước (gộp Task 6 + 7). Gợi ý: `feat(mobile): thông báo hệ thống — nháp, hẹn giờ, gửi ngay`.

---

## Kiểm tra cuối (sau Task 7)

- [ ] `cd backend && npx tsc --noEmit -p tsconfig.json && npx jest && npm run test:integration -- announcements notifications.service`
- [ ] `cd mobile && flutter analyze && flutter test -j 1`
- [ ] Thử thật (nếu có thiết bị + backend dev): soạn → Lưu nháp → mở lại → Hẹn giờ 2 phút nữa → đợi → thông báo hiện trên máy và chuyển sang tab Đã gửi với số "Đẩy thành công".
