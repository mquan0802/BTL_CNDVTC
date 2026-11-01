import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { seedBankRule, seedPendingPayment, signedRequest } from 'src/test-support/bank-listener-fixtures';
import { CREDIT_PATTERN, creditText, debitText } from 'src/test-support/bank-samples';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { BankNotificationsService } from './bank-notifications.service';
import { BankRulesService } from './bank-rules.service';
import { BankNotificationDto } from './dto/bank-notification.dto';
import { ListenerDevicesService } from './listener-devices.service';
import { ReconciliationService } from './reconciliation.service';

const BROKEN_CREDIT = String.raw`\+([\d.,]+)\s*USD`;

describe('Xử lý lại, danh sách lỗi và cảnh báo thanh toán (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let notifications: BankNotificationsService;
  let bankRules: BankRulesService;
  let devices: ListenerDevicesService;
  let settlements: SettlementsService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [ReconciliationService, ListenerDevicesService, BankNotificationsService, BankRulesService]
    });
    ds = moduleRef.get(DataSource);
    notifications = moduleRef.get(BankNotificationsService);
    bankRules = moduleRef.get(BankRulesService);
    devices = moduleRef.get(ListenerDevicesService);
    settlements = moduleRef.get(SettlementsService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  const receive = (
    device: { deviceId: string; deviceSecret: string },
    pkg: string,
    rawText: string,
    postedAt = Date.now()
  ) => {
    const { raw, headers } = signedRequest(device, { pkg, rawText, postedAt });
    return notifications.receive({
      deviceId: headers['X-Device-Id'],
      timestamp: headers['X-Timestamp'],
      signature: headers['X-Signature'],
      rawBody: Buffer.from(raw),
      body: JSON.parse(raw) as BankNotificationDto
    });
  };

  it('parse lỗi → admin thấy rawText trong danh sách lỗi, sửa quy tắc rồi Xử lý lại → COMPLETED (demo bước 10)', async () => {
    const p = await seedPendingPayment(moduleRef);
    const rule = await seedBankRule(ds, { credit: BROKEN_CREDIT });
    const deviceA = await devices.register(p.a.userId, 'Máy A');
    const rawText = creditText(p.refCode, '30,000');

    expect(await receive(deviceA, rule.packageName, rawText)).toBe('PARSE_FAILED');
    expect((await notifications.countPendingParseFailuresByPackage()).get(rule.packageName)).toBe(1);
    expect((await notifications.findPendingParseFailures(rule.packageName)).map((e) => e.rawPayload.rawText)).toEqual([
      rawText
    ]);

    await bankRules.update(rule.ruleId, { creditAmountPattern: CREDIT_PATTERN });

    expect(await notifications.reprocessParseFailures(rule.packageName)).toEqual({
      total: 1,
      outcomes: { COMPLETED: 1 }
    });
    expect((await ds.getRepository(SettlementEntity).findOneByOrFail({ id: p.settlementId })).status).toBe('COMPLETED');
    expect(await notifications.findPendingParseFailures(rule.packageName)).toEqual([]);
  });

  it('Xử lý lại khi người dùng đã xác nhận thủ công trong lúc chờ → không sinh thanh toán thứ hai (Mục 10.2)', async () => {
    const p = await seedPendingPayment(moduleRef);
    const rule = await seedBankRule(ds, { credit: BROKEN_CREDIT });
    const deviceA = await devices.register(p.a.userId, 'Máy A');
    expect(await receive(deviceA, rule.packageName, creditText(p.refCode, '30,000'))).toBe('PARSE_FAILED');

    await settlements.markPaid(p.settlementId, p.b.userId);
    await settlements.confirm(p.settlementId, p.a.userId);
    await bankRules.update(rule.ruleId, { creditAmountPattern: CREDIT_PATTERN });

    // Mục 6.2 ca 4: bằng chứng ngân hàng đầu tiên, đúng số tiền, cho khoản đã bấm tay — chỉ ghi log.
    expect(await notifications.reprocessParseFailures(rule.packageName)).toEqual({
      total: 1,
      outcomes: { DUPLICATE: 1 }
    });
    const rows = await ds.getRepository(SettlementEntity).find({ where: { groupId: p.groupId } });
    expect(rows).toHaveLength(1);
    expect(rows[0]).toMatchObject({ status: 'COMPLETED', actualAmount: null });
    expect(await notifications.countSettlementWarnings(p.settlementId)).toBe(0);
  });

  it('cảnh báo màn chi tiết: đếm lần chuyển thật thứ hai, KHÔNG đếm tiền ra đến muộn hay thông báo bắn lại (Mục 6.2)', async () => {
    const p = await seedPendingPayment(moduleRef);
    const rule = await seedBankRule(ds);
    const deviceA = await devices.register(p.a.userId, 'Máy A');
    const deviceB = await devices.register(p.b.userId, 'Máy B');
    const postedAt = Date.now();
    const first = creditText(p.refCode, '30,000');
    // Lần chuyển thật thứ hai: số dư sau giao dịch khác, nên nguyên văn khác.
    const second = first.replace('5,230,000', '5,260,000');

    expect(await receive(deviceA, rule.packageName, first, postedAt)).toBe('COMPLETED');
    expect(await receive(deviceB, rule.packageName, debitText(p.refCode, '30,000'))).toBe('PAIRED_DEBIT_EVENT');
    // Ca 2: ROM bắn lại đúng thông báo cũ với postedAt mới.
    expect(await receive(deviceA, rule.packageName, first, postedAt + 1)).toBe('DUPLICATE');
    // Ca 1: A chuyển thêm lần nữa thật.
    expect(await receive(deviceA, rule.packageName, second, postedAt + 2)).toBe('SETTLEMENT_ALREADY_FINAL');

    expect(await notifications.countSettlementWarnings(p.settlementId)).toBe(1);
  });
});
