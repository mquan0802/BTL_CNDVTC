import { buildVietQrPayload, crc16CcittFalse } from './vietqr';

describe('crc16CcittFalse', () => {
  it('khớp vector kiểm tra chuẩn CRC-16/CCITT-FALSE ("123456789" → 29B1)', () => {
    expect(crc16CcittFalse('123456789')).toBe('29B1');
  });
});

describe('buildVietQrPayload', () => {
  const base = {
    bankBin: '970422',
    accountNumber: '0123456789',
    accountName: 'NGUYEN VAN A',
    amount: '100000',
    referenceCode: 'BTL7K3M4X'
  };

  it('chứa đúng mã tham chiếu, ở đầu trường nội dung chuyển khoản (Phụ lục C)', () => {
    const payload = buildVietQrPayload(base);
    // Trường 62 (dữ liệu bổ sung) chứa 08<len>BTL7K3M4X — refCode phải nằm ngay đầu, không bị cắt
    expect(payload).toContain('0809BTL7K3M4X');
  });

  it('chứa đúng mã BIN và số tài khoản, không chứa amount của trường khác lẫn vào', () => {
    const payload = buildVietQrPayload(base);
    expect(payload).toContain('970422');
    expect(payload).toContain('0123456789');
    expect(payload).toContain('5406100000'); // tag 54, length 06, value 100000
  });

  it('kết thúc bằng 4 ký tự hex của CRC, tính trên toàn bộ phần trước nó', () => {
    const payload = buildVietQrPayload(base);
    const withoutCrc = payload.slice(0, -4);
    const crc = payload.slice(-4);
    expect(crc).toBe(crc16CcittFalse(withoutCrc));
    expect(crc).toMatch(/^[0-9A-F]{4}$/);
  });

  it('hai lần dựng với cùng tham số cho ra cùng một chuỗi — hàm thuần, không phụ thuộc thời gian hay ngẫu nhiên', () => {
    expect(buildVietQrPayload(base)).toBe(buildVietQrPayload(base));
  });

  it('tên có dấu tiếng Việt → ASCII viết hoa, độ dài TLV và CRC đúng trên chuỗi ASCII', () => {
    const payload = buildVietQrPayload({ ...base, accountName: 'Nguyễn Văn An', city: 'Đà Nẵng' });
    expect(payload).toContain('5913NGUYEN VAN AN');
    expect(payload).toContain('6007DA NANG');
    expect(payload).toMatch(/^[\x20-\x7E]+$/);
    expect(payload.slice(-4)).toBe(crc16CcittFalse(payload.slice(0, -4)));
  });

  it('đổi số tiền thì CRC đổi theo — không phải hằng số dán cứng', () => {
    const a = buildVietQrPayload(base);
    const b = buildVietQrPayload({ ...base, amount: '200000' });
    expect(a.slice(-4)).not.toBe(b.slice(-4));
  });
});
