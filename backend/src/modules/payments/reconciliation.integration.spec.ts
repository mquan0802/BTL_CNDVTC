import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { insertAcceptedEvent, PendingPayment, seedPendingPayment } from 'src/test-support/bank-listener-fixtures';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { ParsedNotification } from './bank-rule-parser';
import { WebhookEventEntity } from './entities/webhook-event.entity';
import { ReconciliationService } from './reconciliation.service';
import { generateReferenceCode } from './reference-code';

describe('ReconciliationService — đối soát (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let reconciliation: ReconciliationService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [ReconciliationService] });
    ds = moduleRef.get(DataSource);
    reconciliation = moduleRef.get(ReconciliationService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const credit = (refCode: string, amount = 30000n): ParsedNotification => ({ direction: 'CREDIT', amount, refCode });
  const debit = (refCode: string, amount = 30000n): ParsedNotification => ({ direction: 'DEBIT', amount, refCode });
  const settlementOf = (id: string) => ds.getRepository(SettlementEntity).findOneByOrFail({ id });
  const eventOf = (id: string) => ds.getRepository(WebhookEventEntity).findOneByOrFail({ id });

  it('tiền vào từ máy người nhận: COMPLETED, ghi số thực nhận, amount giữ nguyên, sự kiện được đánh dấu xong', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);

    expect(await reconciliation.reconcile(eventId, credit(p.refCode, 25000n), [p.a.userId])).toBe('COMPLETED');

    expect(await settlementOf(p.settlementId)).toMatchObject({
      status: 'COMPLETED',
      amount: '30000',
      actualAmount: '25000'
    });
    const event = await eventOf(eventId);
    expect(event.processedAt).toBeInstanceOf(Date);
    expect(event.failureReason).toBeNull();
  });

  it('thiết bị gắn nhiều tài khoản (Mục 12.2): tự chọn đúng người nhận, người đó là người thực hiện', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);

    // Người trả đứng trước trong danh sách — server vẫn phải chọn người NHẬN cho tiền vào.
    expect(await reconciliation.reconcile(eventId, credit(p.refCode), [p.b.userId, p.a.userId])).toBe('COMPLETED');

    await eventually(async () => {
      const entry = await ds
        .getRepository(LedgerEntryEntity)
        .findOneByOrFail({ targetId: p.settlementId, action: LedgerEntryType.SETTLEMENT_CONFIRMED });
      expect(entry.actorUserId).toBe(p.a.userId);
    });
  });

  it('thiết bị không gắn bên kỳ vọng nào → NOT_OWNER; danh sách rỗng → NOT_OWNER', async () => {
    const p = await seedPendingPayment(moduleRef);

    expect(await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [])).toBe(
      'NOT_OWNER'
    );
    expect((await settlementOf(p.settlementId)).status).toBe('PENDING');
  });

  it('máy người TRẢ báo tiền vào → NOT_OWNER, settlement không đổi, sự kiện chưa xử lý', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);

    expect(await reconciliation.reconcile(eventId, credit(p.refCode), [p.b.userId])).toBe('NOT_OWNER');

    expect((await settlementOf(p.settlementId)).status).toBe('PENDING');
    expect(await eventOf(eventId)).toMatchObject({ processedAt: null, failureReason: 'NOT_OWNER' });
  });

  it('tiền ra từ máy người trả: PENDING → AWAITING_CONFIRMATION, actual_amount vẫn NULL (Mục 9.2)', async () => {
    const p = await seedPendingPayment(moduleRef);

    expect(
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), debit(p.refCode), [p.b.userId])
    ).toBe('MARKED_PAID');

    expect(await settlementOf(p.settlementId)).toMatchObject({ status: 'AWAITING_CONFIRMATION', actualAmount: null });
  });

  it('máy người NHẬN báo tiền ra → NOT_OWNER', async () => {
    const p = await seedPendingPayment(moduleRef);

    expect(
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), debit(p.refCode), [p.a.userId])
    ).toBe('NOT_OWNER');
    expect((await settlementOf(p.settlementId)).status).toBe('PENDING');
  });

  it('tiền ra rồi tiền vào, đúng thứ tự: một settlement đi PENDING → AWAITING_CONFIRMATION → COMPLETED', async () => {
    const p = await seedPendingPayment(moduleRef);

    await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), debit(p.refCode), [p.b.userId]);
    expect(
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId])
    ).toBe('COMPLETED');

    expect((await settlementOf(p.settlementId)).status).toBe('COMPLETED');
  });

  it('tiền ra đến SAU khi đã COMPLETED → PAIRED_DEBIT_EVENT, đánh dấu xong, không đổi gì (Mục 6.2 ca 5)', async () => {
    const p = await seedPendingPayment(moduleRef);
    await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId]);
    const late = await insertAcceptedEvent(ds, p.refCode);

    expect(await reconciliation.reconcile(late, debit(p.refCode), [p.b.userId])).toBe('PAIRED_DEBIT_EVENT');

    const event = await eventOf(late);
    expect(event.failureReason).toBe('PAIRED_DEBIT_EVENT');
    expect(event.processedAt).toBeInstanceOf(Date);
  });

  it('tiền vào đến SAU khi đã COMPLETED → SETTLEMENT_ALREADY_FINAL, chưa xử lý, không đổi trạng thái (QĐ-H)', async () => {
    const p = await seedPendingPayment(moduleRef);
    await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId]);
    const second = await insertAcceptedEvent(ds, p.refCode);

    expect(await reconciliation.reconcile(second, credit(p.refCode, 30000n), [p.a.userId])).toBe(
      'SETTLEMENT_ALREADY_FINAL'
    );

    expect(await settlementOf(p.settlementId)).toMatchObject({ status: 'COMPLETED', actualAmount: '30000' });
    expect(await eventOf(second)).toMatchObject({ processedAt: null, failureReason: 'SETTLEMENT_ALREADY_FINAL' });
  });

  describe('tiền vào muộn không có tiền thêm: chỉ ghi log, không cảnh báo (Mục 6.2 ca 2, ca 4)', () => {
    const warnings = async (settlementId: string) => {
      const [{ count }] = await ds.query<{ count: string }[]>(
        `SELECT COUNT(*) AS count FROM webhook_events
         WHERE failure_reason = 'SETTLEMENT_ALREADY_FINAL'
           AND ref_code IN (SELECT ref_code FROM payment_intents WHERE settlement_id = $1)`,
        [settlementId]
      );
      return Number(count);
    };
    const confirmByHand = (p: PendingPayment) =>
      moduleRef.get(SettlementsService).completeSettlement(p.settlementId, null, p.a.userId, 'USER_CLAIM');

    it('ca 2 — máy bắn lại đúng thông báo cũ: DUPLICATE, đánh dấu xong, không cảnh báo', async () => {
      const p = await seedPendingPayment(moduleRef);
      const text = `+30,000VND ${p.refCode} SD 5,230,000`;
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode, text), credit(p.refCode), [p.a.userId]);
      const repost = await insertAcceptedEvent(ds, p.refCode, text);

      expect(await reconciliation.reconcile(repost, credit(p.refCode), [p.a.userId])).toBe('DUPLICATE');

      expect(await eventOf(repost)).toMatchObject({ failureReason: 'REPOSTED_NOTIFICATION' });
      expect((await eventOf(repost)).processedAt).toBeInstanceOf(Date);
      expect(await warnings(p.settlementId)).toBe(0);
    });

    it('ca 4 — người nhận bấm tay trước, thông báo về đúng số tiền: DUPLICATE, không cảnh báo', async () => {
      const p = await seedPendingPayment(moduleRef);
      await confirmByHand(p);
      const late = await insertAcceptedEvent(ds, p.refCode);

      expect(await reconciliation.reconcile(late, credit(p.refCode), [p.a.userId])).toBe('DUPLICATE');

      expect(await eventOf(late)).toMatchObject({ failureReason: 'CONFIRMED_BEFORE_BANK' });
      expect(await settlementOf(p.settlementId)).toMatchObject({ status: 'COMPLETED', actualAmount: null });
      expect(await warnings(p.settlementId)).toBe(0);
    });

    it('ca 4 rồi A chuyển thêm lần nữa (ca 1): lần thứ hai VẪN cảnh báo', async () => {
      const p = await seedPendingPayment(moduleRef);
      await confirmByHand(p);
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId]);

      expect(
        await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId])
      ).toBe('SETTLEMENT_ALREADY_FINAL');
      expect(await warnings(p.settlementId)).toBe(1);
    });

    it('bấm tay rồi thông báo về LỆCH số tiền: cảnh báo, vì đó là thông tin thật', async () => {
      const p = await seedPendingPayment(moduleRef);
      await confirmByHand(p);

      expect(
        await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode, 25000n), [
          p.a.userId
        ])
      ).toBe('SETTLEMENT_ALREADY_FINAL');
      expect(await warnings(p.settlementId)).toBe(1);
    });

    it('yêu cầu đã huỷ mà tiền vẫn về (ca 3): vẫn cảnh báo', async () => {
      const p = await seedPendingPayment(moduleRef);
      await moduleRef.get(SettlementsService).cancel(p.settlementId, p.b.userId);

      expect(
        await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId])
      ).toBe('SETTLEMENT_ALREADY_FINAL');
      expect(await warnings(p.settlementId)).toBe(1);
    });
  });

  it('mã đúng định dạng nhưng không có trong payment_intents → UNKNOWN_REF_CODE', async () => {
    const p = await seedPendingPayment(moduleRef);
    const ghost = generateReferenceCode();

    expect(await reconciliation.reconcile(await insertAcceptedEvent(ds, ghost), credit(ghost), [p.a.userId])).toBe(
      'UNKNOWN_REF_CODE'
    );
  });

  it('mã đã thu hồi vẫn đối soát được, nhật ký ghi chú là mã cũ (Mục 6.1 ca 5, QT-29)', async () => {
    const p = await seedPendingPayment(moduleRef, { revokedIntent: true });

    expect(
      await reconciliation.reconcile(await insertAcceptedEvent(ds, p.refCode), credit(p.refCode), [p.a.userId])
    ).toBe('COMPLETED');

    await eventually(async () => {
      const entry = await ds
        .getRepository(LedgerEntryEntity)
        .findOneByOrFail({ targetId: p.settlementId, action: LedgerEntryType.SETTLEMENT_CONFIRMED });
      expect(entry.afterData).toMatchObject({ source: 'BANK_NOTIFICATION', refCode: p.refCode, staleRefCode: true });
    });
  });

  it('sự kiện đã xử lý xong thì lần gọi sau trả DUPLICATE, không làm gì', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);
    await reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId]);

    expect(await reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId])).toBe('DUPLICATE');
  });

  it('lỗi giữa chừng thì rollback sạch: settlement giữ PENDING, sự kiện chưa xử lý; gọi lại thì xong', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);
    jest.spyOn(moduleRef.get(ExpensesService), 'lockAllActiveExpenses').mockRejectedValueOnce(new Error('boom'));

    await expect(reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId])).rejects.toThrow('boom');

    expect(await settlementOf(p.settlementId)).toMatchObject({ status: 'PENDING', actualAmount: null });
    expect(await eventOf(eventId)).toMatchObject({ processedAt: null, failureReason: null });
    expect(await reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId])).toBe('COMPLETED');
  });

  it('hai sự kiện tiền vào cùng mã chạy đồng thời: đúng một cái hoàn tất', async () => {
    const p = await seedPendingPayment(moduleRef);
    const [e1, e2] = [await insertAcceptedEvent(ds, p.refCode), await insertAcceptedEvent(ds, p.refCode)];

    const outcomes = await Promise.all([
      reconciliation.reconcile(e1, credit(p.refCode), [p.a.userId]),
      reconciliation.reconcile(e2, credit(p.refCode), [p.a.userId])
    ]);

    expect(outcomes.sort()).toEqual(['COMPLETED', 'SETTLEMENT_ALREADY_FINAL']);
  });

  it('cùng MỘT sự kiện chạy đồng thời nhiều lần (máy gửi lại + Xử lý lại): không deadlock, đúng một cái hoàn tất', async () => {
    const p = await seedPendingPayment(moduleRef);
    const eventId = await insertAcceptedEvent(ds, p.refCode);

    const outcomes = await Promise.all(
      Array.from({ length: 5 }, () => reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId]))
    );

    expect(outcomes.filter((o) => o === 'COMPLETED')).toHaveLength(1);
    expect(outcomes.filter((o) => o === 'DUPLICATE')).toHaveLength(4);
  });
});
