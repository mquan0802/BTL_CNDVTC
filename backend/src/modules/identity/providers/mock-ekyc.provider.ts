import { randomUUID } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import {
  CompareFaceInput,
  CompareFaceResult,
  EkycProvider,
  VerifyIdentityInput,
  VerifyIdentityResult
} from './ekyc-provider.interface';

/**
 * Nhà cung cấp giả lập cho demo môn học: không nhận diện ảnh thật, trả kết quả theo `mock.scenario`.
 * shortcut: chỉ kiểm được logic của UyTín, không đo được độ chính xác nhận diện — thay bằng adapter
 * VNPT eKYC / FPT.AI ở giai đoạn thử nghiệm (thiết kế mục 8).
 */
@Injectable()
export class MockEkycProvider implements EkycProvider {
  readonly name = 'mock';

  verifyIdentity({ mock }: VerifyIdentityInput): Promise<VerifyIdentityResult> {
    if (!mock) throw new Error('MockEkycProvider cần mock hints');
    const year = Number(mock.today.slice(0, 4));
    const monthDay = mock.today.slice(4);
    const document = {
      idNumber: mock.idNumber,
      fullName: mock.fullName,
      dateOfBirth: `${mock.scenario === 'UNDERAGE' ? year - 16 : year - 22}${monthDay}`,
      expiryDate: mock.scenario === 'DOCUMENT_EXPIRED' ? `${year - 1}${monthDay}` : `${year + 10}${monthDay}`
    };
    return Promise.resolve({
      providerRef: `mock-${randomUUID()}`,
      document: mock.scenario === 'DOCUMENT_INVALID' ? null : document,
      isLive: mock.scenario !== 'LIVENESS_FAILED',
      livenessScore: mock.scenario === 'LIVENESS_FAILED' ? 0.12 : 0.97,
      faceMatchScore: mock.scenario === 'FACE_MISMATCH' ? 0.41 : 0.93
    });
  }

  compareFace({ mock }: CompareFaceInput): Promise<CompareFaceResult> {
    const scenario = mock?.scenario ?? 'PASS';
    return Promise.resolve({
      providerRef: `mock-${randomUUID()}`,
      isLive: scenario !== 'LIVENESS_FAILED',
      livenessScore: scenario === 'LIVENESS_FAILED' ? 0.12 : 0.97,
      faceMatchScore: scenario === 'FACE_MISMATCH' ? 0.41 : 0.95
    });
  }
}
