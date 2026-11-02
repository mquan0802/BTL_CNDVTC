import {
  configureReferenceCodes,
  CROCKFORD_BASE32,
  generateReferenceCode,
  isValidReferenceCodePrefix,
  referenceCodePattern,
  referenceCodePrefixes
} from './reference-code';

describe('mã tham chiếu', () => {
  afterEach(() => configureReferenceCodes('BTL', ['BTL']));

  describe('mặc định (chưa nạp từ cơ sở dữ liệu): BTL', () => {
    it('luôn bắt đầu bằng BTL và dài đúng 9 ký tự', () => {
      for (let i = 0; i < 50; i++) {
        const code = generateReferenceCode();
        expect(code).toMatch(/^BTL/);
        expect(code).toHaveLength(9);
      }
    });

    it('không bao giờ chứa I, L, O, U — chữ dễ nhầm với số', () => {
      for (let i = 0; i < 200; i++) {
        expect(generateReferenceCode().slice(3)).not.toMatch(/[ILOU]/);
      }
    });

    it('bảng chữ Crockford Base32 đúng 32 ký tự, không trùng lặp', () => {
      expect(CROCKFORD_BASE32).toHaveLength(32);
      expect(new Set(CROCKFORD_BASE32).size).toBe(32);
    });

    it('mọi mã sinh ra khớp đúng mẫu mà phía parser dùng để tìm lại', () => {
      for (let i = 0; i < 200; i++) {
        expect(generateReferenceCode()).toMatch(referenceCodePattern());
      }
    });

    it('tìm đúng mã kể cả khi ngân hàng chèn thêm chữ trước/sau (Phụ lục C)', () => {
      expect('NGUYEN VAN A chuyen tien BTL7K3M4X noi dung khac'.match(referenceCodePattern())?.[0]).toBe('BTL7K3M4X');
    });
  });

  describe('đổi tiền tố qua REF_CODE_PREFIX', () => {
    it('sinh mã bằng tiền tố hiện tại', () => {
      configureReferenceCodes('SPM', ['BTL', 'SPM']);

      expect(generateReferenceCode()).toMatch(/^SPM[0-9A-HJKMNP-TV-Z]{6}$/);
    });

    it('vẫn nhận ra mã cũ — QR đã phát, tiền về muộn', () => {
      configureReferenceCodes('SPM', ['BTL', 'SPM']);

      expect('ND: BTL7K3M4X chuyen tien'.match(referenceCodePattern())?.[0]).toBe('BTL7K3M4X');
      expect('ND: SPM7K3M4X chuyen tien'.match(referenceCodePattern())?.[0]).toBe('SPM7K3M4X');
    });

    it('tiền tố hiện tại luôn nằm trong danh sách nhận diện, kể cả khi bảng chưa có', () => {
      configureReferenceCodes('SPM', ['BTL']);

      expect(referenceCodePrefixes()).toEqual(expect.arrayContaining(['BTL', 'SPM']));
    });

    it('tiền tố chưa biết thì không khớp', () => {
      configureReferenceCodes('SPM', ['SPM']);

      expect('ND: XYZ7K3M4X'.match(referenceCodePattern())).toBeNull();
    });

    it('hai tiền tố lồng nhau (AB, ABC) vẫn tách đúng nhờ đuôi cố định 6 ký tự', () => {
      configureReferenceCodes('ABC', ['AB', 'ABC']);

      expect('ND: ABC7K3M4X'.match(referenceCodePattern())?.[0]).toBe('ABC7K3M4X');
      expect('ND: AB7K3M4X'.match(referenceCodePattern())?.[0]).toBe('AB7K3M4X');
    });
  });

  it('tiền tố hợp lệ: chữ in hoa A–Z, 2–5 ký tự (luật bỏ I L O U chỉ áp cho 6 ký tự ngẫu nhiên)', () => {
    expect(isValidReferenceCodePrefix('BTL')).toBe(true);
    expect(isValidReferenceCodePrefix('SPM')).toBe(true);
    expect(isValidReferenceCodePrefix('AB')).toBe(true);
    expect(isValidReferenceCodePrefix('A')).toBe(false);
    expect(isValidReferenceCodePrefix('ABCDEF')).toBe(false);
    expect(isValidReferenceCodePrefix('spm')).toBe(false);
    expect(isValidReferenceCodePrefix('SP1')).toBe(false);
  });
});
