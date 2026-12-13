import { randomInt, randomUUID } from 'node:crypto';
import { JwtService } from '@nestjs/jwt';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, eventually } from 'src/test-support/integration-module';
import { IdentityService } from '../identity/identity.service';
import { EKYC_PROVIDER } from '../identity/providers/ekyc-provider.interface';
import { MockEkycProvider } from '../identity/providers/mock-ekyc.provider';
import { consentHash } from './credit-sharing.logic';
import { CreditSharingService } from './credit-sharing.service';
import { LenderEntity } from './entities/lender.entity';

const IMAGES = { cccdFront: Buffer.from('front'), cccdBack: Buffer.from('back'), selfie: Buffer.from('selfie') };
const SELFIE = Buffer.from('selfie-consent');

describe('Chia sẻ hồ sơ cho tổ chức tín dụng (EK-03) — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let identity: IdentityService;
  let sharing: CreditSharingService;
  let lender: LenderEntity;
  let otherLender: LenderEntity;
  const userIds: string[] = [];

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [
        IdentityService,
        CreditSharingService,
        { provide: EKYC_PROVIDER, useClass: MockEkycProvider },
        { provide: JwtService, useValue: new JwtService() }
      ]
    });
    ds = moduleRef.get(DataSource);
    identity = moduleRef.get(IdentityService);
    sharing = moduleRef.get(CreditSharingService);
    lender = await ds.getRepository(LenderEntity).findOneByOrFail({ code: 'DEMO_FINANCE' });
    otherLender = await ds
      .getRepository(LenderEntity)
      .save({ code: `T${randomUUID().slice(0, 8)}`, name: 'Ngân hàng khác (test)' });
  });

  afterAll(async () => {
    // credit_share_consents xoá theo users (ON DELETE CASCADE); consent_events chỉ ghi thêm nên giữ lại.
    await ds.query(
      `DELETE FROM notification_deliveries WHERE notification_id IN (SELECT id FROM notifications WHERE user_id = ANY($1::uuid[]))`,
      [userIds]
    );
    await ds.query(`DELETE FROM notifications WHERE user_id = ANY($1::uuid[])`, [userIds]);
    await ds.query(`DELETE FROM users WHERE id = ANY($1::uuid[])`, [userIds]);
    await ds.query(`DELETE FROM lenders WHERE id = $1`, [otherLender.id]);
    await moduleRef.close();
  });

  async function verifiedUser(): Promise<{ id: string; email: string }> {
    const email = `share-${randomUUID()}@test.local`;
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO users (email, username) VALUES ($1, 'Lê Văn Cường') RETURNING id`,
      [email]
    );
    userIds.push(row.id);
    await identity.submit(row.id, IMAGES, {
      consentVersion: '2026-12',
      mockIdNumber: String(randomInt(10 ** 11, 10 ** 12))
    });
    return { id: row.id, email };
  }

  async function request(email: string, scope: 'SCORE' | 'SCORE_AND_HISTORY_12M' = 'SCORE', by = lender) {
    return sharing.requestConsent(by, {
      userEmail: email,
      scope,
      purpose: 'Thẩm định khoản vay tiêu dùng',
      durationDays: 30
    });
  }

  async function approveWithFace(userId: string, consentId: string) {
    const { stepUpToken } = await identity.stepUp(userId, SELFIE, { purpose: 'CONSENT_SIGN', subjectId: consentId });
    return sharing.approve(userId, consentId, stepUpToken);
  }

  const eventTypes = async (consentId: string) =>
    (
      await ds.query<{ type: string }[]>(
        `SELECT type FROM consent_events WHERE consent_id = $1 ORDER BY created_at, type`,
        [consentId]
      )
    ).map((r) => r.type);

  it('TC-10: đồng ý có quét mặt → có consent_hash khớp, đối tác đọc được đúng phạm vi, lần đọc được ghi lại', async () => {
    const user = await verifiedUser();
    const pending = await request(user.email);
    expect(pending).toMatchObject({ status: 'PENDING', lenderName: 'Công ty Tài chính Demo', consentHash: null });

    await expect(sharing.approve(user.id, pending.id, undefined)).rejects.toMatchObject({
      errorCode: 'STEP_UP_REQUIRED'
    });

    const approved = await approveWithFace(user.id, pending.id);
    expect(approved.status).toBe('APPROVED');

    const [row] = await ds.query<Record<string, unknown>[]>(`SELECT * FROM credit_share_consents WHERE id = $1`, [
      pending.id
    ]);
    expect(row.consent_hash).toBe(
      consentHash({
        userId: user.id,
        lenderId: lender.id,
        scope: 'SCORE',
        purpose: 'Thẩm định khoản vay tiêu dùng',
        expiresAt: row.expires_at as Date,
        consentTextVersion: '2026-12',
        stepUpVerificationId: row.step_up_verification_id as string,
        decidedAt: row.decided_at as Date
      })
    );
    const [verification] = await ds.query<{ kind: string; purpose: string }[]>(
      `SELECT kind, purpose FROM identity_verifications WHERE id = $1`,
      [row.step_up_verification_id]
    );
    expect(verification).toEqual({ kind: 'STEP_UP', purpose: 'CONSENT_SIGN' });

    const profile = await sharing.readProfile(lender, pending.id, 'SCORE');
    expect(profile).toMatchObject({
      consentId: pending.id,
      legalName: 'LÊ VĂN CƯỜNG',
      summary: { windowMonths: 12, completedPayments: 0 }
    });
    expect(profile.history).toBeUndefined();

    const [listed] = await sharing.listForUser(user.id);
    expect(listed).toMatchObject({ id: pending.id, accessCount: 1 });
    expect(await eventTypes(pending.id)).toEqual(['REQUESTED', 'APPROVED', 'ACCESSED']);
  });

  it('TC-11: rút lại → đối tác nhận 403 CONSENT_REVOKED, có sự kiện REVOKED, rút lần hai không ghi thêm', async () => {
    const user = await verifiedUser();
    const { id } = await request(user.email);
    await approveWithFace(user.id, id);

    expect((await sharing.revoke(user.id, id)).status).toBe('REVOKED');
    await sharing.revoke(user.id, id);

    await expect(sharing.readProfile(lender, id)).rejects.toMatchObject({ errorCode: 'CONSENT_REVOKED', status: 403 });
    expect(await eventTypes(id)).toEqual(['REQUESTED', 'APPROVED', 'REVOKED']);
  });

  it('TC-12: đòi phạm vi rộng hơn đã đồng ý → 403 SCOPE_NOT_GRANTED; phạm vi đủ thì có lịch sử 12 tháng', async () => {
    const user = await verifiedUser();
    const narrow = await request(user.email, 'SCORE');
    await approveWithFace(user.id, narrow.id);
    await expect(sharing.readProfile(lender, narrow.id, 'SCORE_AND_HISTORY_12M')).rejects.toMatchObject({
      errorCode: 'SCOPE_NOT_GRANTED'
    });

    const wide = await request(user.email, 'SCORE_AND_HISTORY_12M');
    await approveWithFace(user.id, wide.id);
    expect((await sharing.readProfile(lender, wide.id, 'SCORE_AND_HISTORY_12M')).history).toEqual([]);
  });

  it('token quét mặt của yêu cầu này không ký được yêu cầu khác; ký rồi không ký lại được', async () => {
    const user = await verifiedUser();
    const a = await request(user.email);
    const b = await request(user.email);
    const { stepUpToken } = await identity.stepUp(user.id, SELFIE, { purpose: 'CONSENT_SIGN', subjectId: a.id });

    await expect(sharing.approve(user.id, b.id, stepUpToken)).rejects.toMatchObject({ errorCode: 'STEP_UP_INVALID' });
    await sharing.approve(user.id, a.id, stepUpToken);
    await expect(sharing.approve(user.id, a.id, stepUpToken)).rejects.toMatchObject({
      errorCode: 'CONSENT_ALREADY_DECIDED'
    });
  });

  it('từ chối: không đọc được hồ sơ; đối tác khác không đọc được đồng ý không phải của mình', async () => {
    const user = await verifiedUser();
    const declined = await request(user.email);
    expect((await sharing.decline(user.id, declined.id)).status).toBe('DECLINED');
    await expect(sharing.readProfile(lender, declined.id)).rejects.toMatchObject({ errorCode: 'CONSENT_NOT_APPROVED' });

    const approved = await request(user.email);
    await approveWithFace(user.id, approved.id);
    await expect(sharing.readProfile(otherLender, approved.id)).rejects.toMatchObject({
      errorCode: 'CONSENT_NOT_FOUND'
    });
  });

  it('người khác không xem, ký hay rút được yêu cầu của mình', async () => {
    const owner = await verifiedUser();
    const stranger = await verifiedUser();
    const { id } = await request(owner.email);

    expect(await sharing.listForUser(stranger.id)).toEqual([]);
    await expect(sharing.decline(stranger.id, id)).rejects.toMatchObject({ errorCode: 'CONSENT_NOT_FOUND' });
    await expect(sharing.revoke(stranger.id, id)).rejects.toMatchObject({ errorCode: 'CONSENT_NOT_FOUND' });
  });

  it('DB chặn sửa bằng chứng sau khi ký và chặn sửa nhật ký', async () => {
    const user = await verifiedUser();
    const { id } = await request(user.email);
    await approveWithFace(user.id, id);

    await expect(
      ds.query(`UPDATE credit_share_consents SET scope = 'SCORE_AND_HISTORY_12M' WHERE id = $1`, [id])
    ).rejects.toThrow();
    await expect(
      ds.query(`UPDATE credit_share_consents SET expires_at = now() + interval '1 year' WHERE id = $1`, [id])
    ).rejects.toThrow();
    await expect(ds.query(`DELETE FROM consent_events WHERE consent_id = $1`, [id])).rejects.toThrow();
  });

  it('yêu cầu tới email chưa đăng ký → 404; người nhận có thông báo trong hộp thư', async () => {
    await expect(request(`nobody-${randomUUID()}@test.local`)).rejects.toMatchObject({ errorCode: 'USER_NOT_FOUND' });

    const user = await verifiedUser();
    await sharing.requestDemo(user.email);
    await eventually(async () => {
      const rows = await ds.query<{ type: string }[]>(`SELECT type FROM notifications WHERE user_id = $1`, [user.id]);
      expect(rows.map((r) => r.type)).toContain('CREDIT_SHARE_REQUESTED');
    });
  });
});
