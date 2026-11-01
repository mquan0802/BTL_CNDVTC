import { randomUUID } from 'node:crypto';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { signBankNotification } from 'src/modules/payments/listener-signature';
import { generateReferenceCode } from 'src/modules/payments/reference-code';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { CREDIT_PATTERN, creditText, DEBIT_PATTERN, debitText } from './bank-samples';
import { membershipOf, seedExpense, seedGroup } from './integration-module';

export interface Party {
  userId: string;
  memberId: string;
}

export interface PendingPayment {
  groupId: string;
  /** Người nhận (chủ nợ). */
  a: Party;
  /** Người trả. */
  b: Party;
  settlementId: string;
  refCode: string;
}

/** A trả 90.000 chia đều 3 người → B nợ A 30.000. B tự khởi tạo thanh toán QR 30.000 (PENDING) kèm một mã tham chiếu. */
export async function seedPendingPayment(
  moduleRef: TestingModule,
  opts: { revokedIntent?: boolean } = {}
): Promise<PendingPayment> {
  const ds = moduleRef.get(DataSource);
  const g = await seedGroup(ds, 3);
  const [a, b] = g.userIds.slice(0, 2).map((userId, i) => ({ userId, memberId: g.memberIds[i] }));
  await seedExpense(moduleRef.get(ExpensesService), {
    groupId: g.groupId,
    payerUserId: a.userId,
    payerMemberId: a.memberId,
    participantMemberIds: g.memberIds,
    amount: '90000'
  });
  const settlement = await moduleRef
    .get(SettlementsService)
    .createSelfPay(await membershipOf(ds, g.groupId, b.userId), { toMemberId: a.memberId, amount: '30000' });

  const refCode = generateReferenceCode();
  await ds.query(
    `INSERT INTO payment_intents (settlement_id, ref_code, qr_payload, expires_at, revoked_at)
     VALUES ($1, $2, 'qr-test', now() + interval '15 minutes', $3)`,
    [settlement.id, refCode, opts.revokedIntent ? new Date() : null]
  );
  return { groupId: g.groupId, a, b, settlementId: settlement.id, refCode };
}

/**
 * Dòng `webhook_events` đã qua ba lớp phòng vệ, chưa xử lý — điểm vào của đối soát. Mặc định mỗi
 * lần một nguyên văn khác (một thông báo khác); truyền `rawText` trùng để dựng thông báo bị bắn lại.
 */
export async function insertAcceptedEvent(
  ds: DataSource,
  refCode: string,
  rawText = `+30,000VND ${refCode} ${randomUUID()}`
): Promise<string> {
  const [row] = await ds.query<{ id: string }[]>(
    `INSERT INTO webhook_events (idempotency_key, ref_code, raw_payload, signature)
     VALUES ($1, $2, $3, 'test') RETURNING id`,
    [randomUUID(), refCode, JSON.stringify({ pkg: 'vn.test', rawText, postedAt: Date.now(), deviceId: randomUUID() })]
  );
  return row.id;
}

/**
 * Một quy tắc riêng cho từng test (gói riêng) để quy tắc và bộ đếm lỗi của các test không đụng
 * nhau. Ghi thẳng bằng SQL — cố ý bỏ qua bộ kiểm để dựng được cả quy tắc HỎNG cho ca parse lỗi.
 */
export async function seedBankRule(
  ds: DataSource,
  opts: { credit?: string; debit?: string | null } = {}
): Promise<{ packageName: string; ruleId: string }> {
  const suffix = randomUUID().replace(/-/g, '').slice(0, 10);
  const debit = opts.debit === undefined ? DEBIT_PATTERN : opts.debit;
  const packageName = `vn.test.b${suffix}`;
  const [row] = await ds.query<{ id: string }[]>(
    `INSERT INTO bank_rules (code, label, channel, package_name, credit_amount_pattern,
                             debit_amount_pattern, sample_text, debit_sample_text)
     VALUES ($1, 'Ngân hàng test', 'PUSH', $2, $3, $4, $5, $6) RETURNING id`,
    [
      `T_${suffix.toUpperCase()}`,
      packageName,
      opts.credit ?? CREDIT_PATTERN,
      debit,
      creditText(),
      debit ? debitText() : null
    ]
  );
  return { packageName, ruleId: row.id };
}

/** Thân yêu cầu và header đã ký, đúng như Kotlin sẽ gửi (spec Mục 4.2). */
export function signedRequest(
  device: { deviceId: string; deviceSecret: string },
  body: { pkg: string; rawText: string; postedAt?: number },
  timestamp = String(Math.floor(Date.now() / 1000))
): { raw: string; headers: Record<'X-Device-Id' | 'X-Timestamp' | 'X-Signature', string> } {
  const raw = JSON.stringify({ pkg: body.pkg, rawText: body.rawText, postedAt: body.postedAt ?? Date.now() });
  return {
    raw,
    headers: {
      'X-Device-Id': device.deviceId,
      'X-Timestamp': timestamp,
      'X-Signature': signBankNotification(device.deviceSecret, timestamp, raw)
    }
  };
}
