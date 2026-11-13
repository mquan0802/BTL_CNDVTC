import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { seedToken, seedUser } from 'src/test-support/notification-fixtures';
import { AnnouncementsService } from './announcements.service';
import { PushAdapter, PushMessage } from './channels/push.adapter';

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
    ds.query(`DELETE FROM announcements WHERE created_by IN (SELECT id FROM users WHERE email LIKE '%@test.local')`);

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
      expect(new Date(moved.sendAt).getTime()).toBeGreaterThan(new Date(scheduled.sendAt).getTime());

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
    let deliver: jest.SpyInstance<Promise<void>, Parameters<AnnouncementsService['deliver']>>;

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

        const [edit] = await Promise.allSettled([
          service.update(id, { title: '[TEST] bản mới' }),
          service.sendDue([id])
        ]);

        expect(deliver).toHaveBeenCalledTimes(1);
        const sentTitle = deliver.mock.calls[0][0].title;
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
      const tok = {
        ok: `ok-${randomUUID()}`,
        dead: `dead-${randomUUID()}`,
        bad: `bad-${randomUUID()}`,
        off: `off-${randomUUID()}`
      };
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
});
