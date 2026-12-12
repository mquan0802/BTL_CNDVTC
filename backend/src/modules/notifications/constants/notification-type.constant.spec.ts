import {
  isMandatory,
  MANDATORY_TYPES,
  NOTIFICATION_TYPE_KEYS,
  NOTIFICATION_TYPES,
  ttlMsOf
} from './notification-type.constant';

const HOUR = 3_600_000;

describe('danh mục loại thông báo', () => {
  it('có đúng 14 loại, mỗi key vừa cột varchar(40)', () => {
    expect(NOTIFICATION_TYPE_KEYS).toHaveLength(14);
    for (const key of NOTIFICATION_TYPE_KEYS) expect(key.length).toBeLessThanOrEqual(40);
  });

  it('chỉ DEBT_REMINDER là bắt buộc — cơ chế đòi nợ không thể bị người nợ tự tắt', () => {
    expect(MANDATORY_TYPES).toEqual(['DEBT_REMINDER', 'PAYOUT_ACCOUNT_CHANGED']);
    expect(isMandatory('DEBT_REMINDER')).toBe(true);
    expect(isMandatory('SYSTEM_ANNOUNCEMENT')).toBe(false);
  });

  it('EXPENSE_UPDATED tắt được — sửa nhiều lần sinh nhiều thông báo, người nhận phải có quyền từ chối', () => {
    expect(isMandatory('EXPENSE_UPDATED')).toBe(false);
  });

  it('hạn dùng: nhắc nợ và cảnh báo đổi tài khoản 24 giờ, thông báo hệ thống 7 ngày, còn lại 1 giờ', () => {
    expect(ttlMsOf('DEBT_REMINDER')).toBe(24 * HOUR);
    expect(ttlMsOf('PAYOUT_ACCOUNT_CHANGED')).toBe(24 * HOUR);
    expect(ttlMsOf('SYSTEM_ANNOUNCEMENT')).toBe(7 * 24 * HOUR);
    const others = NOTIFICATION_TYPE_KEYS.filter(
      (t) => t !== 'DEBT_REMINDER' && t !== 'SYSTEM_ANNOUNCEMENT' && t !== 'PAYOUT_ACCOUNT_CHANGED'
    );
    for (const type of others) expect(NOTIFICATION_TYPES[type].ttlMs).toBe(HOUR);
  });
});
