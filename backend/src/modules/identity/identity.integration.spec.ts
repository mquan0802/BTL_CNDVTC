import { randomInt, randomUUID } from 'node:crypto';
import { JwtService } from '@nestjs/jwt';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { env } from 'src/config/env';
import { createIntegrationModule } from 'src/test-support/integration-module';
import { decryptFaceReference, hmacIdNumber, identityEventHash } from './identity.logic';
import { IdentityService } from './identity.service';
import { EKYC_PROVIDER } from './providers/ekyc-provider.interface';
import { MockEkycProvider } from './providers/mock-ekyc.provider';

const IMAGES = { cccdFront: Buffer.from('front'), cccdBack: Buffer.from('back'), selfie: Buffer.from('selfie-bytes') };

describe('IdentityService (EK-01) — tích hợp Postgres thật', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let service: IdentityService;
  const userIds: string[] = [];

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({
      providers: [
        IdentityService,
        { provide: EKYC_PROVIDER, useClass: MockEkycProvider },
        { provide: JwtService, useValue: new JwtService() }
      ]
    });
    ds = moduleRef.get(DataSource);
    service = moduleRef.get(IdentityService);
  });

  afterAll(async () => {
    // identity_verifications chỉ ghi thêm (trigger chặn xoá) nên giữ nguyên, như ledger_entries.
    await ds.query(`DELETE FROM users WHERE id = ANY($1::uuid[])`, [userIds]);
    await moduleRef.close();
  });

  async function newUser(username = 'Nguyễn Văn An'): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(`INSERT INTO users (email, username) VALUES ($1, $2) RETURNING id`, [
      `kyc-${randomUUID()}@test.local`,
      username
    ]);
    userIds.push(row.id);
    return row.id;
  }

  const uniqueIdNumber = () => String(randomInt(10 ** 11, 10 ** 12));

  it('TC-01: đúng người → VERIFIED, lưu HMAC thay số CCCD, ảnh tham chiếu mã hoá, event hash khớp', async () => {
    const userId = await newUser();
    const idNumber = uniqueIdNumber();
    const res = await service.submit(userId, IMAGES, { consentVersion: '2026-12', mockIdNumber: idNumber });

    expect(res).toMatchObject({
      result: 'PASSED',
      rejectReason: null,
      kycStatus: 'VERIFIED',
      legalName: 'NGUYỄN VĂN AN'
    });
    expect(res.attemptsLeft).toBe(4);

    const [user] = await ds.query<{ kyc_id_hmac: string; face_reference_enc: Buffer }[]>(
      `SELECT kyc_id_hmac, face_reference_enc FROM users WHERE id = $1`,
      [userId]
    );
    expect(user.kyc_id_hmac).toBe(hmacIdNumber(env.identity.masterKey, idNumber));
    expect(decryptFaceReference(env.identity.masterKey, user.face_reference_enc)).toEqual(IMAGES.selfie);

    const [row] = await ds.query<Record<string, unknown>[]>(`SELECT * FROM identity_verifications WHERE user_id = $1`, [
      userId
    ]);
    expect(row).toMatchObject({ kind: 'ONBOARDING', result: 'PASSED', consent_version: '2026-12' });
    expect(JSON.stringify(row)).not.toContain(idNumber);
    expect(row.event_hash).toBe(
      identityEventHash({
        userId,
        kind: 'ONBOARDING',
        result: 'PASSED',
        idNumberHmac: row.id_number_hmac as string,
        providerRef: row.provider_ref as string,
        createdAt: row.created_at as Date
      })
    );
  });

  it.each([
    ['TC-02', 'LIVENESS_FAILED'],
    ['TC-03', 'FACE_MISMATCH'],
    ['—', 'DOCUMENT_INVALID'],
    ['—', 'DOCUMENT_EXPIRED'],
    ['—', 'UNDERAGE']
  ] as const)('%s: kịch bản %s → REJECTED, vẫn ghi lần thử, user chưa xác minh', async (_tc, scenario) => {
    const userId = await newUser();
    const res = await service.submit(userId, IMAGES, { consentVersion: '2026-12', mockScenario: scenario });
    expect(res).toMatchObject({ result: 'REJECTED', rejectReason: scenario, kycStatus: 'UNVERIFIED', attemptsLeft: 4 });
    const [{ count }] = await ds.query<{ count: string }[]>(
      `SELECT count(*) FROM identity_verifications WHERE user_id = $1 AND result = 'REJECTED'`,
      [userId]
    );
    expect(count).toBe('1');
  });

  it('TC-04: CCCD đã gắn tài khoản khác → IDENTITY_ALREADY_LINKED, kể cả khi hai yêu cầu chạy song song', async () => {
    const [a, b] = [await newUser(), await newUser()];
    const idNumber = uniqueIdNumber();
    const results = await Promise.all(
      [a, b].map((id) => service.submit(id, IMAGES, { consentVersion: '2026-12', mockIdNumber: idNumber }))
    );
    expect(results.map((r) => r.result).sort()).toEqual(['PASSED', 'REJECTED']);
    expect(results.find((r) => r.result === 'REJECTED')?.rejectReason).toBe('IDENTITY_ALREADY_LINKED');
  });

  it('đã xác minh thì không gửi lại được', async () => {
    const userId = await newUser();
    await service.submit(userId, IMAGES, { consentVersion: '2026-12', mockIdNumber: uniqueIdNumber() });
    await expect(service.submit(userId, IMAGES, { consentVersion: '2026-12' })).rejects.toMatchObject({
      errorCode: 'ALREADY_VERIFIED'
    });
  });

  it('quá 5 lần trong 24 giờ → TOO_MANY_ATTEMPTS', async () => {
    const userId = await newUser();
    for (let i = 0; i < 5; i++) {
      await service.submit(userId, IMAGES, { consentVersion: '2026-12', mockScenario: 'FACE_MISMATCH' });
    }
    const error = await service.submit(userId, IMAGES, { consentVersion: '2026-12' }).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(BusinessException);
    expect((error as BusinessException).errorCode).toBe('TOO_MANY_ATTEMPTS');
    expect((await service.getStatus(userId)).attemptsLeft).toBe(0);
  });

  it('huỷ xác minh xoá ảnh và HMAC, ghi sự kiện REVOKED, CCCD dùng lại được; lịch sử không sửa/xoá được', async () => {
    const [a, b] = [await newUser(), await newUser()];
    const idNumber = uniqueIdNumber();
    await service.submit(a, IMAGES, { consentVersion: '2026-12', mockIdNumber: idNumber });

    expect(await service.revoke(a)).toMatchObject({ kycStatus: 'UNVERIFIED', legalName: null, verifiedAt: null });
    const [user] = await ds.query<{ kyc_id_hmac: string | null; face_reference_enc: Buffer | null }[]>(
      `SELECT kyc_id_hmac, face_reference_enc FROM users WHERE id = $1`,
      [a]
    );
    expect(user).toEqual({ kyc_id_hmac: null, face_reference_enc: null });
    await expect(service.revoke(a)).resolves.toMatchObject({ kycStatus: 'UNVERIFIED' });
    const kinds = await ds.query<{ kind: string }[]>(
      `SELECT kind FROM identity_verifications WHERE user_id = $1 ORDER BY created_at`,
      [a]
    );
    expect(kinds.map((k) => k.kind)).toEqual(['ONBOARDING', 'REVOKED']);

    const res = await service.submit(b, IMAGES, { consentVersion: '2026-12', mockIdNumber: idNumber });
    expect(res.result).toBe('PASSED');

    await expect(
      ds.query(`UPDATE identity_verifications SET result = 'PASSED' WHERE user_id = $1`, [a])
    ).rejects.toThrow(/append-only/);
    await expect(ds.query(`DELETE FROM identity_verifications WHERE user_id = $1`, [a])).rejects.toThrow(/append-only/);
  });
});
