import { HttpStatus, Inject, Injectable } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import { MoreThan, QueryFailedError, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { env } from 'src/config/env';
import { UserEntity } from '../auth/entities/user.entity';
import {
  IdentityStatusResponseDto,
  StepUpDto,
  StepUpResultResponseDto,
  SubmitVerificationDto,
  VerificationResultResponseDto
} from './dto/identity.dto';
import { IdentityVerificationEntity } from './entities/identity-verification.entity';
import {
  decryptFaceReference,
  encryptFaceReference,
  evaluateFaceCheck,
  evaluateVerification,
  hmacIdNumber,
  IdentityRejectReason,
  identityEventHash,
  MAX_ATTEMPTS_PER_DAY,
  payoutSubject,
  STEP_UP_TTL_SECONDS,
  StepUpPurpose,
  stepUpTokenSecret,
  toBankAccountName,
  vietnamToday
} from './identity.logic';
import { EKYC_PROVIDER, EkycProvider, IdentityDocument, MockHints } from './providers/ekyc-provider.interface';

export interface IdentityImages {
  cccdFront: Buffer;
  cccdBack: Buffer;
  selfie: Buffer;
}

const DAY_MS = 24 * 60 * 60 * 1000;
const STEP_UP_AUDIENCE = 'step-up';

interface StepUpClaims {
  sub: string;
  purpose: StepUpPurpose;
  subject: string;
  /** `identity_verifications.id` của lần quét cấp ra token — EK-03 lưu vào bản ghi đồng ý làm bằng chứng. */
  vid: string;
}

/**
 * eKYC EK-01: xác minh danh tính lần đầu (thiết kế mục 3). EK-02: quét mặt xác nhận (step-up) trước thao tác
 * nhạy cảm (mục 4.3). Server quyết định, app chỉ chụp ảnh.
 */
@Injectable()
export class IdentityService {
  constructor(
    @InjectRepository(UserEntity) private readonly userRepo: Repository<UserEntity>,
    @InjectRepository(IdentityVerificationEntity)
    private readonly verificationRepo: Repository<IdentityVerificationEntity>,
    @Inject(EKYC_PROVIDER) private readonly provider: EkycProvider,
    private readonly jwtService: JwtService
  ) {}

  async getStatus(userId: string): Promise<IdentityStatusResponseDto> {
    const user = await this.findUserOrThrow(userId);
    return this.toStatus(user, await this.attemptsInLastDay(userId));
  }

  async submit(
    userId: string,
    images: IdentityImages,
    dto: SubmitVerificationDto
  ): Promise<VerificationResultResponseDto> {
    const user = await this.findUserOrThrow(userId);
    if (user.kycStatus === 'VERIFIED') {
      throw new BusinessException('ALREADY_VERIFIED', 'Tài khoản đã xác minh danh tính', HttpStatus.CONFLICT);
    }
    const attempts = await this.attemptsInLastDay(userId);
    if (attempts >= MAX_ATTEMPTS_PER_DAY) {
      throw new BusinessException(
        'TOO_MANY_ATTEMPTS',
        `Bạn đã thử ${MAX_ATTEMPTS_PER_DAY} lần trong 24 giờ, vui lòng thử lại sau`,
        HttpStatus.TOO_MANY_REQUESTS
      );
    }

    const now = new Date();
    const today = vietnamToday(now);
    const result = await this.provider.verifyIdentity({ ...images, mock: this.mockHints(user, dto, today) });
    const idNumberHmac = result.document ? hmacIdNumber(env.identity.masterKey, result.document.idNumber) : null;
    let reason: IdentityRejectReason | null = evaluateVerification(result, today, env.identity.faceMatchThreshold);

    const row = this.verificationRepo.create({
      userId,
      kind: 'ONBOARDING',
      provider: this.provider.name,
      providerRef: result.providerRef,
      consentVersion: dto.consentVersion,
      idNumberHmac,
      faceMatchScore: result.faceMatchScore.toFixed(4),
      livenessScore: result.livenessScore.toFixed(4),
      createdAt: now
    });

    if (reason === null) {
      try {
        await this.markVerified(user, row, result.document, idNumberHmac, images.selfie);
      } catch (error) {
        if (!this.isDuplicateIdentity(error)) throw error;
        reason = 'IDENTITY_ALREADY_LINKED';
      }
    }
    if (reason !== null) {
      await this.verificationRepo.insert(this.sealed({ ...row, result: 'REJECTED', rejectReason: reason }));
    }

    const updated = await this.findUserOrThrow(userId);
    return {
      ...this.toStatus(updated, attempts + 1),
      result: reason === null ? 'PASSED' : 'REJECTED',
      rejectReason: reason
    };
  }

  /**
   * Quét mặt so với ảnh tham chiếu lưu lúc eKYC. Đạt thì cấp step-up token (5 phút) gắn với trạng thái hiện tại
   * của thứ sắp đổi (`subjectOf`), nên token chỉ dùng được cho đúng một lần đổi.
   */
  async stepUp(userId: string, selfie: Buffer, dto: StepUpDto): Promise<StepUpResultResponseDto> {
    const user = await this.userRepo.findOne({
      where: { id: userId },
      select: { id: true, kycStatus: true, bankCode: true, bankAccountNo: true, faceReferenceEnc: true }
    });
    if (!user) throw new BusinessException('USER_NOT_FOUND', 'Không tìm thấy người dùng', HttpStatus.NOT_FOUND);
    if (user.kycStatus !== 'VERIFIED' || !user.faceReferenceEnc) throw this.kycRequired();
    const failures = await this.stepUpFailuresInLastDay(userId);
    if (failures >= MAX_ATTEMPTS_PER_DAY) {
      throw new BusinessException(
        'STEP_UP_LOCKED',
        `Quét mặt không khớp ${MAX_ATTEMPTS_PER_DAY} lần trong 24 giờ, thao tác này tạm khoá`,
        HttpStatus.TOO_MANY_REQUESTS
      );
    }
    if (this.provider.name !== 'mock' && dto.mockScenario !== undefined) {
      throw new BusinessException('MOCK_FIELDS_NOT_ALLOWED', 'Chỉ dùng trường mock* khi chạy nhà cung cấp giả lập');
    }

    const result = await this.provider.compareFace({
      reference: decryptFaceReference(env.identity.masterKey, user.faceReferenceEnc),
      selfie,
      mock: this.provider.name === 'mock' ? { scenario: dto.mockScenario ?? 'PASS' } : undefined
    });
    const reason = evaluateFaceCheck(result, env.identity.faceMatchThreshold);
    const now = new Date();
    const inserted = await this.verificationRepo.insert(
      this.sealed(
        this.verificationRepo.create({
          userId,
          kind: 'STEP_UP',
          purpose: dto.purpose,
          result: reason === null ? 'PASSED' : 'REJECTED',
          rejectReason: reason,
          provider: this.provider.name,
          providerRef: result.providerRef,
          consentVersion: null,
          idNumberHmac: null,
          faceMatchScore: result.faceMatchScore.toFixed(4),
          livenessScore: result.livenessScore.toFixed(4),
          createdAt: now
        })
      )
    );

    const attemptsLeft = Math.max(0, MAX_ATTEMPTS_PER_DAY - failures - (reason === null ? 0 : 1));
    if (reason !== null)
      return { result: 'REJECTED', rejectReason: reason, stepUpToken: null, expiresAt: null, attemptsLeft };
    const claims: StepUpClaims = {
      sub: userId,
      purpose: dto.purpose,
      subject: this.subjectOf(user, dto.purpose, dto.subjectId),
      vid: (inserted.identifiers[0] as { id: string }).id
    };
    const stepUpToken = await this.jwtService.signAsync(claims, {
      secret: stepUpTokenSecret(env.identity.masterKey),
      audience: STEP_UP_AUDIENCE,
      expiresIn: STEP_UP_TTL_SECONDS
    });
    const expiresAt = new Date(now.getTime() + STEP_UP_TTL_SECONDS * 1000).toISOString();
    return { result: 'PASSED', rejectReason: null, stepUpToken, expiresAt, attemptsLeft };
  }

  /**
   * Ném 403 nếu thiếu token, token sai chữ ký/hết hạn, hoặc trạng thái đã đổi kể từ lúc cấp token. Trả id lần
   * quét mặt đã cấp token. `subjectId`: thứ được xác nhận khi mục đích không suy được từ user (EK-03: id đồng ý).
   */
  async assertStepUp(
    user: UserEntity,
    purpose: StepUpPurpose,
    token: string | undefined,
    subjectId?: string
  ): Promise<string> {
    if (!token) {
      throw new BusinessException(
        'STEP_UP_REQUIRED',
        'Cần quét khuôn mặt để xác nhận thao tác này',
        HttpStatus.FORBIDDEN,
        { purpose }
      );
    }
    let claims: StepUpClaims | undefined;
    try {
      claims = await this.jwtService.verifyAsync<StepUpClaims>(token, {
        secret: stepUpTokenSecret(env.identity.masterKey),
        audience: STEP_UP_AUDIENCE
      });
    } catch {
      claims = undefined;
    }
    if (
      claims?.sub !== user.id ||
      claims.purpose !== purpose ||
      claims.subject !== this.subjectOf(user, purpose, subjectId)
    ) {
      throw new BusinessException(
        'STEP_UP_INVALID',
        'Lần quét khuôn mặt đã hết hạn hoặc không còn hợp lệ, vui lòng quét lại',
        HttpStatus.FORBIDDEN,
        { purpose }
      );
    }
    return claims.vid;
  }

  kycRequired(): BusinessException {
    return new BusinessException(
      'KYC_REQUIRED',
      'Cần xác minh danh tính (eKYC) trước khi thực hiện thao tác này',
      HttpStatus.FORBIDDEN
    );
  }

  /** Người dùng tự huỷ xác minh: xoá ảnh tham chiếu và HMAC CCCD. Gọi lại khi chưa xác minh thì không làm gì. */
  async revoke(userId: string): Promise<IdentityStatusResponseDto> {
    const user = await this.findUserOrThrow(userId);
    if (user.kycStatus === 'VERIFIED') {
      await this.clearVerification(userId);
    }
    return this.getStatus(userId);
  }

  @Transactional()
  private async markVerified(
    user: UserEntity,
    row: IdentityVerificationEntity,
    document: IdentityDocument,
    idNumberHmac: string,
    selfie: Buffer
  ): Promise<void> {
    // Cập nhật user trước: UQ_users_kyc_id_hmac ném 23505 nếu CCCD đã gắn tài khoản khác, cả khi chạy song song.
    await this.userRepo.update(user.id, {
      kycStatus: 'VERIFIED',
      legalName: document.fullName.trim(),
      kycVerifiedAt: row.createdAt,
      kycIdHmac: idNumberHmac,
      faceReferenceEnc: encryptFaceReference(env.identity.masterKey, selfie)
    });
    await this.verificationRepo.insert(this.sealed({ ...row, result: 'PASSED', rejectReason: null }));
  }

  @Transactional()
  private async clearVerification(userId: string): Promise<void> {
    await this.userRepo.update(userId, {
      kycStatus: 'UNVERIFIED',
      legalName: null,
      kycVerifiedAt: null,
      kycIdHmac: null,
      faceReferenceEnc: null
    });
    await this.verificationRepo.insert(
      this.sealed(
        this.verificationRepo.create({
          userId,
          kind: 'REVOKED',
          result: 'PASSED',
          rejectReason: null,
          provider: this.provider.name,
          providerRef: null,
          consentVersion: null,
          idNumberHmac: null,
          faceMatchScore: null,
          livenessScore: null,
          createdAt: new Date()
        })
      )
    );
  }

  private sealed(row: Omit<IdentityVerificationEntity, 'id' | 'eventHash'>): IdentityVerificationEntity {
    return this.verificationRepo.create({ ...row, eventHash: identityEventHash(row) });
  }

  /** Provider giả lập cần biết kịch bản và danh tính giả; adapter thật không nhận trường mock nào. */
  private mockHints(user: UserEntity, dto: SubmitVerificationDto, today: string): MockHints | undefined {
    const hasMockFields =
      dto.mockScenario !== undefined || dto.mockIdNumber !== undefined || dto.mockFullName !== undefined;
    if (this.provider.name !== 'mock') {
      if (hasMockFields) {
        throw new BusinessException('MOCK_FIELDS_NOT_ALLOWED', 'Chỉ dùng trường mock* khi chạy nhà cung cấp giả lập');
      }
      return undefined;
    }
    return {
      scenario: dto.mockScenario ?? 'PASS',
      // Mặc định mỗi tài khoản một số CCCD giả khác nhau, để nhiều người demo cùng lúc không bị coi là trùng.
      idNumber: dto.mockIdNumber ?? user.id.replace(/\D/g, '').padEnd(12, '0').slice(0, 12),
      fullName: dto.mockFullName ?? user.username.toLocaleUpperCase('vi-VN'),
      today
    };
  }

  private subjectOf(
    user: Pick<UserEntity, 'bankCode' | 'bankAccountNo'>,
    purpose: StepUpPurpose,
    subjectId: string | undefined
  ): string {
    switch (purpose) {
      case 'PAYOUT_CHANGE':
        return payoutSubject(user.bankCode, user.bankAccountNo);
      case 'CONSENT_SIGN':
        // Đồng ý chỉ ký được một lần (PENDING → APPROVED) nên gắn token với id đồng ý là đủ chống dùng lại.
        return `consent:${subjectId ?? ''}`;
    }
  }

  private stepUpFailuresInLastDay(userId: string): Promise<number> {
    return this.verificationRepo.count({
      where: { userId, kind: 'STEP_UP', result: 'REJECTED', createdAt: MoreThan(new Date(Date.now() - DAY_MS)) }
    });
  }

  private attemptsInLastDay(userId: string): Promise<number> {
    return this.verificationRepo.count({
      where: { userId, kind: 'ONBOARDING', createdAt: MoreThan(new Date(Date.now() - DAY_MS)) }
    });
  }

  private isDuplicateIdentity(error: unknown): boolean {
    const driver =
      error instanceof QueryFailedError ? (error.driverError as { code?: string; constraint?: string }) : null;
    return driver?.code === '23505' && driver.constraint === 'UQ_users_kyc_id_hmac';
  }

  private toStatus(user: UserEntity, attempts: number): IdentityStatusResponseDto {
    return {
      kycStatus: user.kycStatus,
      legalName: user.legalName,
      bankAccountName: user.legalName ? toBankAccountName(user.legalName) : null,
      verifiedAt: user.kycVerifiedAt?.toISOString() ?? null,
      attemptsLeft: Math.max(0, MAX_ATTEMPTS_PER_DAY - attempts)
    };
  }

  private async findUserOrThrow(userId: string): Promise<UserEntity> {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) throw new BusinessException('USER_NOT_FOUND', 'Không tìm thấy người dùng', HttpStatus.NOT_FOUND);
    return user;
  }
}
