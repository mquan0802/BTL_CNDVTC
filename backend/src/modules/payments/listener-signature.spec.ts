import { createHmac } from 'node:crypto';
import {
  bankEventFingerprint,
  deriveDeviceSecret,
  isTimestampFresh,
  signBankNotification,
  verifyBankNotificationSignature
} from './listener-signature';

// Bộ vector cố định — phía Kotlin phải ra ĐÚNG ba chuỗi hex này từ cùng đầu vào.
const VECTOR = {
  masterKey: 'test-master-key-0123456789abcdef0123',
  deviceId: '11111111-1111-4111-8111-111111111111',
  timestamp: '1760600000',
  body: '{"pkg":"com.mbmobile","rawText":"GD: +2,000VND ND: BTL7K3M4X","postedAt":1760600000000}',
  secret: '73928d31c21a4ec3b8a67eb708103c2c04265652097be3a8d575e3db42be43b1',
  signature: '3c01d9785db7d53b20dcdc7e315c4684ba5370f76936d43450dbbd1421f52cf6',
  fingerprint: '393dc66b8a08cd1caf79c1007f910bad6b1d3ba35c4ec832e8140fe69ca6495f'
};

describe('listener-signature', () => {
  it('khớp bộ vector cố định', () => {
    expect(deriveDeviceSecret(VECTOR.masterKey, VECTOR.deviceId)).toBe(VECTOR.secret);
    expect(signBankNotification(VECTOR.secret, VECTOR.timestamp, VECTOR.body)).toBe(VECTOR.signature);
    expect(bankEventFingerprint('com.mbmobile', 'GD: +2,000VND ND: BTL7K3M4X', 1760600000000)).toBe(VECTOR.fingerprint);
  });

  it('khoá HMAC là byte UTF-8 của chuỗi hex secret, KHÔNG phải hex đã giải mã', () => {
    const viaUtf8 = createHmac('sha256', Buffer.from(VECTOR.secret, 'utf8'))
      .update(`${VECTOR.timestamp}.${VECTOR.body}`)
      .digest('hex');
    expect(viaUtf8).toBe(VECTOR.signature);
  });

  it('xác minh đúng chữ ký thật, chấp nhận cả hex viết hoa', () => {
    const body = Buffer.from(VECTOR.body);
    expect(verifyBankNotificationSignature(VECTOR.secret, VECTOR.timestamp, body, VECTOR.signature)).toBe(true);
    expect(verifyBankNotificationSignature(VECTOR.secret, VECTOR.timestamp, body, VECTOR.signature.toUpperCase())).toBe(
      true
    );
  });

  it('sửa một byte thân yêu cầu thì sai', () => {
    const tampered = Buffer.from(VECTOR.body.replace('2,000', '9,000'));
    expect(verifyBankNotificationSignature(VECTOR.secret, VECTOR.timestamp, tampered, VECTOR.signature)).toBe(false);
  });

  it('timestamp nằm trong phần được ký: đổi X-Timestamp mà giữ chữ ký cũ thì sai', () => {
    expect(
      verifyBankNotificationSignature(VECTOR.secret, '1760600999', Buffer.from(VECTOR.body), VECTOR.signature)
    ).toBe(false);
  });

  it('chữ ký thiếu, sai độ dài hoặc không phải hex thì trả false, không ném lỗi', () => {
    const body = Buffer.from(VECTOR.body);
    for (const bad of [undefined, '', 'abc', 'z'.repeat(64), `${VECTOR.signature}00`]) {
      expect(verifyBankNotificationSignature(VECTOR.secret, VECTOR.timestamp, body, bad)).toBe(false);
    }
  });

  it('mỗi thiết bị một secret', () => {
    expect(deriveDeviceSecret(VECTOR.masterKey, '22222222-2222-4222-8222-222222222222')).not.toBe(VECTOR.secret);
  });

  describe('isTimestampFresh (lớp 2)', () => {
    const now = 1760600000 * 1000;

    it('lệch tối đa 300 giây theo cả hai chiều', () => {
      expect(isTimestampFresh('1760600000', now)).toBe(true);
      expect(isTimestampFresh(String(1760600000 - 300), now)).toBe(true);
      expect(isTimestampFresh(String(1760600000 + 300), now)).toBe(true);
      expect(isTimestampFresh(String(1760600000 - 301), now)).toBe(false);
      expect(isTimestampFresh(String(1760600000 + 301), now)).toBe(false);
    });

    it('thiếu hoặc không phải số nguyên giây thì không hợp lệ', () => {
      for (const bad of [undefined, '', 'abc', '1760600000.5', '-1760600000']) {
        expect(isTimestampFresh(bad, now)).toBe(false);
      }
    });
  });
});
