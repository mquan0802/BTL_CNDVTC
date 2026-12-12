import { randomInt, randomUUID } from 'node:crypto';
import { JwtService } from '@nestjs/jwt';
import { TestingModule } from '@nestjs/testing';
import { DataSource, Repository } from 'typeorm';
import { createIntegrationModule, eventually, purgeSeeded, seedGroup } from 'src/test-support/integration-module';
import { UserEntity } from '../auth/entities/user.entity';
import { IdentityService } from '../identity/identity.service';
import { EKYC_PROVIDER } from '../identity/providers/ekyc-provider.interface';
import { MockEkycProvider } from '../identity/providers/mock-ekyc.provider';
import { NotificationsService } from '../notifications/notifications.service';
import { BankRuleEntity } from '../payments/entities/bank-rule.entity';
import { UsersService } from './users.service';

const IMAGES = { cccdFront: Buffer.from('front'), cccdBack: Buffer.from('back'), selfie: Buffer.from('selfie') };
const SELFIE = Buffer.from('selfie-step-up');

describe('Đổi tài khoản nhận tiền có quét mặt (EK-02) — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let identity: IdentityService;
  let users: UsersService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [
        IdentityService,
        { provide: EKYC_PROVIDER, useClass: MockEkycProvider },
        { provide: JwtService, useValue: new JwtService() }
      ]
    });
    ds = moduleRef.get(DataSource);
    identity = moduleRef.get(IdentityService);
    // Module test thay UsersService bằng bản giả nên dựng bản thật ở đây; bảng quy tắc ngân hàng giả lập MB, VCB.
    const bankRules = { find: () => Promise.resolve([{ bankCode: 'MB' }, { bankCode: 'VCB' }]) };
    users = new UsersService(
      ds.getRepository(UserEntity),
      bankRules as unknown as Repository<BankRuleEntity>,
      identity,
      moduleRef.get(NotificationsService)
    );
  });

  afterAll(async () => {
    await ds.query(
      `DELETE FROM payment_intents WHERE settlement_id IN (SELECT id FROM settlements WHERE group_id = ANY($1::uuid[]))`,
      [seeded.groupIds]
    );
    await ds.query(`DELETE FROM settlements WHERE group_id = ANY($1::uuid[])`, [seeded.groupIds]);
    await ds.query(
      `DELETE FROM notification_deliveries WHERE notification_id IN (SELECT id FROM notifications WHERE user_id = ANY($1::uuid[]))`,
      [seeded.userIds]
    );
    await ds.query(`DELETE FROM notifications WHERE user_id = ANY($1::uuid[])`, [seeded.userIds]);
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  });

  /** Nhóm 2 người, người 2 (payee) đã eKYC và có tài khoản VCB; một QR đang sống trỏ vào tài khoản đó. */
  async function verifiedPayeeWithLiveQr(): Promise<{ payeeId: string; intentId: string }> {
    const ctx = await seedGroup(ds, 2);
    seeded.groupIds.push(ctx.groupId);
    seeded.userIds.push(...ctx.userIds);
    const payeeId = ctx.userIds[1];
    await identity.submit(payeeId, IMAGES, {
      consentVersion: '2026-12',
      mockIdNumber: String(randomInt(10 ** 11, 10 ** 12)),
      mockFullName: 'Trần Thị Bình'
    });
    await users.upsertPayoutAccount(payeeId, {
      bankCode: 'VCB',
      accountNumber: '0123456789',
      accountName: 'TRAN THI BINH'
    });
    const [settlement] = await ds.query<{ id: string }[]>(
      `INSERT INTO settlements (group_id, payer_member_id, payee_member_id, amount, payment_method, status, created_by_member_id)
       VALUES ($1, $2, $3, 1000, 'MANUAL', 'PENDING', $2) RETURNING id`,
      [ctx.groupId, ctx.memberIds[0], ctx.memberIds[1]]
    );
    const [intent] = await ds.query<{ id: string }[]>(
      `INSERT INTO payment_intents (settlement_id, ref_code, qr_payload) VALUES ($1, $2, 'qr-old') RETURNING id`,
      [settlement.id, `T${randomUUID().replace(/-/g, '').slice(0, 10).toUpperCase()}`]
    );
    return { payeeId, intentId: intent.id };
  }

  const newAccount = { bankCode: 'MB', accountNumber: '9999888877', accountName: 'Trần Thị Bình' };
  const revokedAt = async (intentId: string) =>
    (
      await ds.query<{ revoked_at: Date | null }[]>(`SELECT revoked_at FROM payment_intents WHERE id = $1`, [intentId])
    )[0].revoked_at;

  it('TC-05: đổi số không kèm token → 403 STEP_UP_REQUIRED, tài khoản và QR giữ nguyên', async () => {
    const { payeeId, intentId } = await verifiedPayeeWithLiveQr();

    await expect(users.upsertPayoutAccount(payeeId, newAccount)).rejects.toMatchObject({
      errorCode: 'STEP_UP_REQUIRED',
      status: 403
    });
    expect(await users.getPayoutAccount(payeeId)).toMatchObject({ bankCode: 'VCB', accountNumber: '0123456789' });
    expect(await revokedAt(intentId)).toBeNull();
  });

  it('TC-06: quét mặt đạt → đổi được, QR cũ bị thu hồi, có cảnh báo; dùng lại token lần hai → STEP_UP_INVALID', async () => {
    const { payeeId, intentId } = await verifiedPayeeWithLiveQr();
    const stepUp = await identity.stepUp(payeeId, SELFIE, { purpose: 'PAYOUT_CHANGE' });
    expect(stepUp).toMatchObject({ result: 'PASSED', rejectReason: null, attemptsLeft: 5 });

    await users.upsertPayoutAccount(payeeId, newAccount, stepUp.stepUpToken);

    expect(await users.getPayoutAccount(payeeId)).toEqual({
      bankCode: 'MB',
      accountNumber: '9999888877',
      accountName: 'TRAN THI BINH'
    });
    expect(await revokedAt(intentId)).not.toBeNull();
    await eventually(async () => {
      const rows = await ds.query<{ body: string }[]>(
        `SELECT body FROM notifications WHERE user_id = $1 AND type = 'PAYOUT_ACCOUNT_CHANGED'`,
        [payeeId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].body).toContain('MB ****8877');
    });

    await expect(
      users.upsertPayoutAccount(payeeId, { ...newAccount, accountNumber: '1111222233' }, stepUp.stepUpToken)
    ).rejects.toMatchObject({ errorCode: 'STEP_UP_INVALID' });
    const [row] = await ds.query<{ kind: string; purpose: string; result: string }[]>(
      `SELECT kind, purpose, result FROM identity_verifications WHERE user_id = $1 AND kind = 'STEP_UP'`,
      [payeeId]
    );
    expect(row).toEqual({ kind: 'STEP_UP', purpose: 'PAYOUT_CHANGE', result: 'PASSED' });
  });

  it('TC-07: mặt không khớp → không cấp token; sai 5 lần trong 24 giờ → STEP_UP_LOCKED', async () => {
    const { payeeId } = await verifiedPayeeWithLiveQr();
    for (let i = 4; i >= 0; i--) {
      const res = await identity.stepUp(payeeId, SELFIE, { purpose: 'PAYOUT_CHANGE', mockScenario: 'FACE_MISMATCH' });
      expect(res).toMatchObject({
        result: 'REJECTED',
        rejectReason: 'FACE_MISMATCH',
        stepUpToken: null,
        attemptsLeft: i
      });
    }
    await expect(identity.stepUp(payeeId, SELFIE, { purpose: 'PAYOUT_CHANGE' })).rejects.toMatchObject({
      errorCode: 'STEP_UP_LOCKED',
      status: 429
    });
  });

  it('token của người khác, hoặc token giả, không dùng được', async () => {
    const a = await verifiedPayeeWithLiveQr();
    const b = await verifiedPayeeWithLiveQr();
    const tokenOfA = (await identity.stepUp(a.payeeId, SELFIE, { purpose: 'PAYOUT_CHANGE' })).stepUpToken;

    await expect(users.upsertPayoutAccount(b.payeeId, newAccount, tokenOfA)).rejects.toMatchObject({
      errorCode: 'STEP_UP_INVALID'
    });
    await expect(users.upsertPayoutAccount(b.payeeId, newAccount, 'not-a-jwt')).rejects.toMatchObject({
      errorCode: 'STEP_UP_INVALID'
    });
  });

  it('chưa eKYC: không quét mặt xác nhận được và không khai báo được tài khoản', async () => {
    const ctx = await seedGroup(ds, 1);
    seeded.groupIds.push(ctx.groupId);
    seeded.userIds.push(...ctx.userIds);
    const [userId] = ctx.userIds;

    await expect(identity.stepUp(userId, SELFIE, { purpose: 'PAYOUT_CHANGE' })).rejects.toMatchObject({
      errorCode: 'KYC_REQUIRED'
    });
    await expect(users.upsertPayoutAccount(userId, newAccount)).rejects.toMatchObject({ errorCode: 'KYC_REQUIRED' });
  });

  it('dòng STEP_UP vẫn chỉ ghi thêm: không sửa được', async () => {
    const { payeeId } = await verifiedPayeeWithLiveQr();
    await identity.stepUp(payeeId, SELFIE, { purpose: 'PAYOUT_CHANGE' });

    await expect(
      ds.query(`UPDATE identity_verifications SET result = 'REJECTED' WHERE user_id = $1 AND kind = 'STEP_UP'`, [
        payeeId
      ])
    ).rejects.toThrow();
  });
});
