import { cccdExpiry, parseCccdQr } from './cccd-qr';

describe('parseCccdQr', () => {
  it('đọc số CCCD, họ tên, ngày sinh và suy hạn thẻ', () => {
    expect(parseCccdQr('001099012345|123456789|Nguyễn Văn An|15031996|Nam|Hà Nội|20082021')).toEqual({
      idNumber: '001099012345',
      fullName: 'Nguyễn Văn An',
      dateOfBirth: '1996-03-15',
      expiryDate: '2036-03-15'
    });
  });

  it('trả null khi không phải QR của CCCD', () => {
    expect(parseCccdQr('https://example.com')).toBeNull();
    expect(parseCccdQr('00109901234|x|Tên|15031999|Nam|HN|20082021')).toBeNull();
    expect(parseCccdQr('001099012345|x|  |15031999|Nam|HN|20082021')).toBeNull();
    expect(parseCccdQr('001099012345|x|Tên|31021999|Nam|HN|20082021')).toBeNull();
    expect(parseCccdQr('001099012345|x|Tên|15031999|Nam|HN')).toBeNull();
  });
});

describe('cccdExpiry', () => {
  it('hết hạn ở mốc tuổi kế tiếp', () => {
    expect(cccdExpiry('2005-06-01', '2021-01-10')).toBe('2030-06-01');
  });

  it('cấp trong 2 năm trước mốc thì dùng tới mốc sau', () => {
    expect(cccdExpiry('1998-06-01', '2021-08-01')).toBe('2038-06-01');
  });

  it('cấp từ 58 tuổi thì không thời hạn', () => {
    expect(cccdExpiry('1960-06-01', '2021-01-10')).toBeNull();
  });
});
