import { vietnamDateKey } from './vietnam-time';

describe('vietnamDateKey', () => {
  it('lấy ngày theo giờ VN, không theo UTC', () => {
    expect(vietnamDateKey(new Date('2026-11-30T16:59:59.000Z'))).toBe('2026-11-30');
    expect(vietnamDateKey(new Date('2026-11-30T17:00:00.000Z'))).toBe('2026-12-01');
  });

  it('đệm số 0 cho tháng và ngày một chữ số', () => {
    expect(vietnamDateKey(new Date('2027-01-05T03:00:00.000Z'))).toBe('2027-01-05');
  });
});
