import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { insertAcceptedEvent, seedPendingPayment } from 'src/test-support/bank-listener-fixtures';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { ParsedNotification } from './bank-rule-parser';
import { ReconciliationService } from './reconciliation.service';

/**
 * Đo thật transaction đối soát (spec cổng lắng nghe, Mục 4.5): thời gian giữ khoá `FOR UPDATE` trên
 * settlement chính là thời gian cả transaction, và câu nặng nhất là khoá hàng loạt chi tiêu của nhóm.
 *
 * Hai con số khác nhau, đừng nhầm: `wall` gồm cả độ trễ mạng tới DB (Neon ở xa thì mỗi câu lệnh cộng
 * thêm một vòng đi-về), còn `execution` do chính Postgres báo (EXPLAIN ANALYZE) là công việc thật của DB.
 */
describe('ReconciliationService — thời gian transaction (Postgres thật)', () => {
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

  const credit = (refCode: string): ParsedNotification => ({ direction: 'CREDIT', amount: 30000n, refCode });

  /** Thêm `count` chi tiêu ACTIVE vào nhóm bằng một câu SQL; không có chia phần vì đối soát không đọc tới. */
  async function addActiveExpenses(groupId: string, memberId: string, userId: string, count: number): Promise<void> {
    await ds.query(
      `INSERT INTO expenses (group_id, title, paid_by_member_id, created_by, amount, split_type, spent_at)
       SELECT $1, 'Chi hàng loạt ' || n, $2, $3, 1000, 'EQUAL', now() FROM generate_series(1, $4::int) AS n`,
      [groupId, memberId, userId, count]
    );
  }

  /** Thời gian Postgres tự báo cho câu khoá chi tiêu, chạy trong transaction rồi huỷ để dữ liệu còn nguyên. */
  async function lockStatementExecutionMs(groupId: string): Promise<number> {
    const qr = ds.createQueryRunner();
    await qr.connect();
    await qr.startTransaction();
    try {
      const plan = (await qr.query(
        `EXPLAIN (ANALYZE, FORMAT TEXT)
         UPDATE expenses SET status = 'LOCKED', version = version + 1
         WHERE group_id = $1 AND status = 'ACTIVE' RETURNING id`,
        [groupId]
      )) as { 'QUERY PLAN': string }[];
      const line = plan.map((r) => r['QUERY PLAN']).find((l) => l.startsWith('Execution Time'));
      return Number(/([\d.]+) ms/.exec(line ?? '')?.[1]);
    } finally {
      await qr.rollbackTransaction();
      await qr.release();
    }
  }

  async function roundTripMs(): Promise<number> {
    await ds.query('SELECT 1');
    const t0 = performance.now();
    for (let i = 0; i < 5; i++) await ds.query('SELECT 1');
    return (performance.now() - t0) / 5;
  }

  it.each([10, 500, 3000])('nhóm có %i chi tiêu đang hoạt động: đo thời gian giữ khoá', async (count) => {
    const p = await seedPendingPayment(moduleRef);
    await addActiveExpenses(p.groupId, p.a.memberId, p.a.userId, count);
    const eventId = await insertAcceptedEvent(ds, p.refCode);

    const rtt = await roundTripMs();
    const execution = await lockStatementExecutionMs(p.groupId);
    const t0 = performance.now();
    expect(await reconciliation.reconcile(eventId, credit(p.refCode), [p.a.userId])).toBe('COMPLETED');
    const wall = performance.now() - t0;

    // Một thanh toán = MỘT dòng nhật ký (ghi nền sau commit), bất kể nhóm có bao nhiêu chi tiêu bị khoá.
    const ledger = ds.getRepository(LedgerEntryEntity);
    const tLedger = performance.now();
    await eventually(async () => {
      const rows = await ledger.find({
        where: {
          groupId: p.groupId,
          action: LedgerEntryType.SETTLEMENT_CONFIRMED
        }
      });
      expect(rows).toHaveLength(1);
      expect(rows[0].afterData).toMatchObject({ lockedExpenseCount: count + 1 });
    });
    const ledgerMs = performance.now() - tLedger;

    console.log(
      `[đo] ${count + 1} chi tiêu | 1 vòng mạng ≈ ${rtt.toFixed(1)}ms | ` +
        `câu UPDATE expenses (Postgres tự báo) = ${execution.toFixed(1)}ms | cả reconcile (gồm mạng) = ${wall.toFixed(0)}ms | ` +
        `nhật ký nền ghi xong sau thêm ${ledgerMs.toFixed(0)}ms`
    );

    // Ngưỡng rộng cố ý: bắt hồi quy cỡ bậc độ lớn (mất chỉ mục, khoá quét cả bảng), không bắt dao động mạng.
    expect(execution).toBeLessThan(1000);
    expect(wall).toBeLessThan(10_000);

    await ds.query(`DELETE FROM expenses WHERE group_id = $1 AND title LIKE 'Chi hàng loạt %'`, [p.groupId]);
  });
});
