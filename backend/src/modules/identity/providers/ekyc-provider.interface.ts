/** Nhà cung cấp eKYC (VNPT eKYC, FPT.AI, …) — thay adapter mà không sửa service. */
export const EKYC_PROVIDER = Symbol('EKYC_PROVIDER');

/** Thông tin đọc được từ CCCD. Ngày dạng YYYY-MM-DD. */
export interface IdentityDocument {
  idNumber: string;
  fullName: string;
  dateOfBirth: string;
  /** `null`: CCCD không thời hạn. */
  expiryDate: string | null;
}

export interface VerifyIdentityInput {
  cccdFront: Buffer;
  cccdBack: Buffer;
  selfie: Buffer;
  /** Chỉ provider giả lập đọc; adapter thật bỏ qua. */
  mock?: MockHints;
}

export interface VerifyIdentityResult {
  providerRef: string;
  /** `null`: không đọc được CCCD. */
  document: IdentityDocument | null;
  /** Kết luận chống giả mạo (ảnh in, màn hình, mặt nạ) của nhà cung cấp. */
  isLive: boolean;
  livenessScore: number;
  /** Mức khớp ảnh chân dung với ảnh trên CCCD, 0–1. */
  faceMatchScore: number;
}

export const MOCK_SCENARIOS = [
  'PASS',
  'LIVENESS_FAILED',
  'FACE_MISMATCH',
  'DOCUMENT_INVALID',
  'DOCUMENT_EXPIRED',
  'UNDERAGE'
] as const;
export type MockScenario = (typeof MOCK_SCENARIOS)[number];

export interface MockHints {
  scenario: MockScenario;
  idNumber: string;
  fullName: string;
  /** Hôm nay theo giờ Việt Nam, YYYY-MM-DD — để dựng ngày sinh/hạn CCCD theo kịch bản. */
  today: string;
}

export interface CompareFaceInput {
  /** Ảnh chân dung tham chiếu lưu lúc xác minh lần đầu (đã giải mã). */
  reference: Buffer;
  selfie: Buffer;
  mock?: Pick<MockHints, 'scenario'>;
}

export interface CompareFaceResult {
  providerRef: string;
  isLive: boolean;
  livenessScore: number;
  faceMatchScore: number;
}

export interface EkycProvider {
  readonly name: string;
  verifyIdentity(input: VerifyIdentityInput): Promise<VerifyIdentityResult>;
  compareFace(input: CompareFaceInput): Promise<CompareFaceResult>;
}
