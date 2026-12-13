import {
  ageOn,
  decryptFaceReference,
  encryptFaceReference,
  evaluateFaceCheck,
  evaluateVerification,
  hmacIdNumber,
  identityEventHash,
  payoutSubject,
  stepUpTokenSecret,
  toBankAccountName,
  vietnamToday
} from './identity.logic';
import { VerifyIdentityResult } from './providers/ekyc-provider.interface';

const KEY = 'k'.repeat(32);
const TODAY = '2026-12-13';

function result(overrides: Partial<VerifyIdentityResult> = {}): VerifyIdentityResult {
  return {
    providerRef: 'ref-1',
    document: {
      idNumber: '001200012345',
      fullName: 'NGUYỄN VĂN AN',
      dateOfBirth: '2004-05-20',
      expiryDate: '2036-05-20'
    },
    isLive: true,
    livenessScore: 0.97,
    faceMatchScore: 0.93,
    ...overrides
  };
}

describe('identity.logic — quy tắc xét duyệt EK-01', () => {
  it('đủ điều kiện thì không có lý do từ chối', () => {
    expect(evaluateVerification(result(), TODAY, 0.8)).toBeNull();
  });

  it.each([
    ['không đọc được CCCD', 'DOCUMENT_INVALID', { document: null }],
    ['ảnh giả (không phải người thật)', 'LIVENESS_FAILED', { isLive: false }],
    ['mặt không khớp CCCD', 'FACE_MISMATCH', { faceMatchScore: 0.79 }]
  ])('%s → %s', (_name, reason, overrides) => {
    expect(evaluateVerification(result(overrides as Partial<VerifyIdentityResult>), TODAY, 0.8)).toBe(reason);
  });

  it('điểm khớp đúng bằng ngưỡng thì đạt', () => {
    expect(evaluateVerification(result({ faceMatchScore: 0.8 }), TODAY, 0.8)).toBeNull();
  });

  it('CCCD hết hạn hôm qua bị từ chối, hết hạn hôm nay vẫn dùng được, không thời hạn thì đạt', () => {
    const doc = result().document;
    expect(evaluateVerification(result({ document: { ...doc, expiryDate: '2026-12-12' } }), TODAY, 0.8)).toBe(
      'DOCUMENT_EXPIRED'
    );
    expect(evaluateVerification(result({ document: { ...doc, expiryDate: TODAY } }), TODAY, 0.8)).toBeNull();
    expect(evaluateVerification(result({ document: { ...doc, expiryDate: null } }), TODAY, 0.8)).toBeNull();
  });

  it('đủ 18 tuổi đúng ngày sinh nhật mới đạt', () => {
    const doc = result().document;
    expect(evaluateVerification(result({ document: { ...doc, dateOfBirth: '2008-12-13' } }), TODAY, 0.8)).toBeNull();
    expect(evaluateVerification(result({ document: { ...doc, dateOfBirth: '2008-12-14' } }), TODAY, 0.8)).toBe(
      'UNDERAGE'
    );
  });

  it('ageOn tính tuổi tròn', () => {
    expect(ageOn('2000-12-13', TODAY)).toBe(26);
    expect(ageOn('2000-12-14', TODAY)).toBe(25);
  });

  it('ngày hôm nay theo giờ Việt Nam (UTC+7)', () => {
    expect(vietnamToday(new Date('2026-12-12T17:00:00Z'))).toBe('2026-12-13');
    expect(vietnamToday(new Date('2026-12-12T16:59:59Z'))).toBe('2026-12-12');
  });
});

describe('identity.logic — dữ liệu sinh trắc', () => {
  it('HMAC số CCCD ổn định, không chứa số CCCD, đổi khoá thì đổi kết quả', () => {
    const hmac = hmacIdNumber(KEY, '001200012345');
    expect(hmac).toMatch(/^[0-9a-f]{64}$/);
    expect(hmac).not.toContain('001200012345');
    expect(hmacIdNumber(KEY, ' 001200012345 ')).toBe(hmac);
    expect(hmacIdNumber('x'.repeat(32), '001200012345')).not.toBe(hmac);
  });

  it('mã hoá ảnh tham chiếu giải mã lại được, mỗi lần mã hoá một khác, sai khoá thì lỗi', () => {
    const image = Buffer.from('anh-chan-dung');
    const blob = encryptFaceReference(KEY, image);
    expect(blob.includes(image)).toBe(false);
    expect(decryptFaceReference(KEY, blob)).toEqual(image);
    expect(encryptFaceReference(KEY, image).equals(blob)).toBe(false);
    expect(() => decryptFaceReference('x'.repeat(32), blob)).toThrow();
  });

  it('dữ liệu mã hoá bị sửa một byte thì không giải mã được', () => {
    const blob = encryptFaceReference(KEY, Buffer.from('anh-chan-dung'));
    blob[blob.length - 1] ^= 1;
    expect(() => decryptFaceReference(KEY, blob)).toThrow();
  });

  it('event hash đổi khi bất kỳ trường nào đổi', () => {
    const event = {
      userId: 'u1',
      kind: 'ONBOARDING',
      result: 'PASSED',
      idNumberHmac: 'h',
      providerRef: 'r',
      createdAt: new Date('2026-12-13T00:00:00Z')
    };
    const hash = identityEventHash(event);
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
    expect(identityEventHash({ ...event, result: 'REJECTED' })).not.toBe(hash);
    expect(identityEventHash({ ...event, createdAt: new Date('2026-12-13T00:00:01Z') })).not.toBe(hash);
  });
});

describe('eKYC EK-02: hàm thuần', () => {
  it('toBankAccountName bỏ dấu, đ→D, viết hoa, gộp khoảng trắng', () => {
    expect(toBankAccountName('  Nguyễn Văn  Đạt ')).toBe('NGUYEN VAN DAT');
    expect(toBankAccountName('Trần Thị Ánh Tuyết')).toBe('TRAN THI ANH TUYET');
  });

  it('payoutSubject đổi khi đổi ngân hàng hoặc số, giữ nguyên khi không đổi', () => {
    const base = payoutSubject('VCB', '0123456789');
    expect(payoutSubject('VCB', '0123456789')).toBe(base);
    expect(payoutSubject('MB', '0123456789')).not.toBe(base);
    expect(payoutSubject('VCB', '0123456780')).not.toBe(base);
    expect(payoutSubject(null, null)).not.toBe(base);
  });

  it('khoá ký step-up token khác khoá con khác và đổi theo master key', () => {
    expect(stepUpTokenSecret(KEY)).not.toBe(stepUpTokenSecret(`${KEY}x`));
    expect(stepUpTokenSecret(KEY)).toMatch(/^[0-9a-f]{64}$/);
  });

  it('evaluateFaceCheck: liveness trước, rồi điểm khớp', () => {
    expect(evaluateFaceCheck({ isLive: false, faceMatchScore: 0.99 }, 0.8)).toBe('LIVENESS_FAILED');
    expect(evaluateFaceCheck({ isLive: true, faceMatchScore: 0.79 }, 0.8)).toBe('FACE_MISMATCH');
    expect(evaluateFaceCheck({ isLive: true, faceMatchScore: 0.8 }, 0.8)).toBeNull();
  });

  it('hash sự kiện step-up phụ thuộc purpose, dòng cũ không có purpose giữ nguyên hash', () => {
    const event = {
      userId: 'u',
      kind: 'ONBOARDING',
      result: 'PASSED',
      idNumberHmac: null,
      providerRef: null,
      createdAt: new Date(0)
    };
    expect(identityEventHash({ ...event, purpose: null })).toBe(identityEventHash(event));
    expect(identityEventHash({ ...event, kind: 'STEP_UP', purpose: 'PAYOUT_CHANGE' })).not.toBe(
      identityEventHash({ ...event, kind: 'STEP_UP' })
    );
  });
});
