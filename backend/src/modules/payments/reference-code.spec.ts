import { CROCKFORD_BASE32, generateReferenceCode, REFERENCE_CODE_PATTERN } from './reference-code';

describe('generateReferenceCode', () => {
  it('luôn bắt đầu bằng BTL và dài đúng 9 ký tự', () => {
    for (let i = 0; i < 50; i++) {
      const code = generateReferenceCode();
      expect(code).toMatch(/^BTL/);
      expect(code).toHaveLength(9);
    }
  });

  it('không bao giờ chứa I, L, O, U — chữ dễ nhầm với số', () => {
    for (let i = 0; i < 200; i++) {
      const suffix = generateReferenceCode().slice(3);
      expect(suffix).not.toMatch(/[ILOU]/);
    }
  });

  it('bảng chữ Crockford Base32 đúng 32 ký tự, không trùng lặp', () => {
    expect(CROCKFORD_BASE32).toHaveLength(32);
    expect(new Set(CROCKFORD_BASE32).size).toBe(32);
  });

  it('mọi mã sinh ra khớp đúng REFERENCE_CODE_PATTERN mà phía parser sẽ dùng để tìm lại', () => {
    for (let i = 0; i < 200; i++) {
      expect(generateReferenceCode()).toMatch(REFERENCE_CODE_PATTERN);
    }
  });

  it('REFERENCE_CODE_PATTERN tìm đúng mã kể cả khi ngân hàng chèn thêm chữ trước/sau (Phụ lục C)', () => {
    const match = 'NGUYEN VAN A chuyen tien BTL7K3M4X noi dung khac'.match(REFERENCE_CODE_PATTERN);
    expect(match?.[0]).toBe('BTL7K3M4X');
  });
});
