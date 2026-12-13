import { HttpStatus, Injectable, OnModuleInit } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { env } from 'src/config/env';
import { UserEntity } from '../auth/entities/user.entity';
import { IdentityService } from '../identity/identity.service';
import { NotificationsService } from '../notifications/notifications.service';
import {
  CONSENT_TEXT_VERSION,
  consentAccessError,
  consentEventHash,
  consentHash,
  CreditShareScope,
  DEMO_LENDER_CODE,
  sha256Hex
} from './credit-sharing.logic';
import {
  ConsentResponseDto,
  CreateConsentRequestDto,
  CreditProfileMonthDto,
  CreditProfileResponseDto,
  CreditProfileSummaryDto
} from './dto/credit-sharing.dto';
import { ConsentEventEntity, ConsentEventType } from './entities/consent-event.entity';
import { CreditShareConsentEntity } from './entities/credit-share-consent.entity';
import { LenderEntity } from './entities/lender.entity';

const DAY_MS = 24 * 60 * 60 * 1000;

const ACCESS_ERROR_MESSAGES = {
  CONSENT_NOT_APPROVED: 'Người dùng chưa đồng ý chia sẻ hồ sơ',
  CONSENT_REVOKED: 'Người dùng đã rút lại đồng ý chia sẻ hồ sơ',
  CONSENT_EXPIRED: 'Đồng ý chia sẻ hồ sơ đã hết hạn',
  SCOPE_NOT_GRANTED: 'Phạm vi yêu cầu rộng hơn phạm vi người dùng đã đồng ý'
} as const;

/**
 * eKYC EK-03: chia sẻ hồ sơ uy tín cho tổ chức tín dụng (thiết kế mục 5). Đồng ý phải ký bằng quét mặt; rút lại
 * thì không cần (rút phải dễ hơn đồng ý). Mọi bước, kể cả mỗi lần đối tác đọc, ghi vào `consent_events`.
 */
@Injectable()
export class CreditSharingService implements OnModuleInit {
  constructor(
    @InjectRepository(CreditShareConsentEntity) private readonly consentRepo: Repository<CreditShareConsentEntity>,
    @InjectRepository(ConsentEventEntity) private readonly eventRepo: Repository<ConsentEventEntity>,
    @InjectRepository(LenderEntity) private readonly lenderRepo: Repository<LenderEntity>,
    @InjectRepository(UserEntity) private readonly userRepo: Repository<UserEntity>,
    private readonly identityService: IdentityService,
    private readonly notificationsService: NotificationsService
  ) {}

  /** Khoá API của đối tác demo lấy từ env: đổi env rồi khởi động lại là xoay khoá. */
  async onModuleInit(): Promise<void> {
    const key = env.creditSharing.demoPartnerApiKey;
    if (key) await this.lenderRepo.update({ code: DEMO_LENDER_CODE }, { apiKeyHash: sha256Hex(key) });
  }

  @Transactional()
  async requestConsent(lender: LenderEntity, dto: CreateConsentRequestDto): Promise<ConsentResponseDto> {
    // shortcut: trả 404 khi email chưa đăng ký nên đối tác dò được ai có tài khoản; bản thật nên trả 202 như nhau.
    const user = await this.userRepo.findOne({ where: { email: dto.userEmail, status: 'ACTIVE' } });
    if (!user) throw new BusinessException('USER_NOT_FOUND', 'Không tìm thấy người dùng', HttpStatus.NOT_FOUND);

    const consent = await this.consentRepo.save(
      this.consentRepo.create({
        userId: user.id,
        lenderId: lender.id,
        scope: dto.scope,
        purpose: dto.purpose.trim(),
        durationDays: dto.durationDays,
        status: 'PENDING',
        createdAt: new Date()
      })
    );
    await this.appendEvent(consent, 'REQUESTED');
    this.notificationsService.notifyAfterCommit(() =>
      Promise.resolve([
        {
          type: 'CREDIT_SHARE_REQUESTED' as const,
          recipientIds: [user.id],
          title: 'Yêu cầu xem hồ sơ uy tín',
          body: `${lender.name} muốn xem hồ sơ uy tín của bạn để: ${consent.purpose}. Mở app để đồng ý hoặc từ chối.`,
          data: { type: 'CREDIT_SHARE_REQUESTED', consentId: consent.id }
        }
      ])
    );
    return this.toResponse({ ...consent, lender }, new Map());
  }

  async requestDemo(userEmail: string, scope: CreditShareScope = 'SCORE_AND_HISTORY_12M'): Promise<ConsentResponseDto> {
    const lender = await this.lenderRepo.findOneOrFail({ where: { code: DEMO_LENDER_CODE } });
    return this.requestConsent(lender, {
      userEmail,
      scope,
      purpose: 'Thẩm định khoản vay tiêu dùng (yêu cầu thử)',
      durationDays: 30
    });
  }

  async listForUser(userId: string): Promise<ConsentResponseDto[]> {
    const consents = await this.consentRepo.find({
      where: { userId },
      relations: { lender: true },
      order: { createdAt: 'DESC' }
    });
    const stats = await this.accessStats(consents.map((c) => c.id));
    return consents.map((c) => this.toResponse(c, stats));
  }

  /** Ký đồng ý: cần eKYC và token quét mặt (`CONSENT_SIGN`) gắn với đúng yêu cầu này. */
  @Transactional()
  async approve(userId: string, consentId: string, stepUpToken: string | undefined): Promise<ConsentResponseDto> {
    const consent = await this.pendingOwnedOrThrow(userId, consentId);
    const user = await this.userRepo.findOneOrFail({ where: { id: userId } });
    if (user.kycStatus !== 'VERIFIED') throw this.identityService.kycRequired();
    const verificationId = await this.identityService.assertStepUp(user, 'CONSENT_SIGN', stepUpToken, consentId);

    const decidedAt = new Date();
    const expiresAt = new Date(decidedAt.getTime() + consent.durationDays * DAY_MS);
    const approved = {
      status: 'APPROVED' as const,
      decidedAt,
      expiresAt,
      consentTextVersion: CONSENT_TEXT_VERSION,
      stepUpVerificationId: verificationId
    };
    const hash = consentHash({ ...consent, ...approved });
    await this.decideOrThrow(consentId, { ...approved, consentHash: hash });
    const updated = { ...consent, ...approved, consentHash: hash };
    await this.appendEvent(updated, 'APPROVED', decidedAt);
    return this.toResponse(updated, new Map());
  }

  @Transactional()
  async decline(userId: string, consentId: string): Promise<ConsentResponseDto> {
    const consent = await this.pendingOwnedOrThrow(userId, consentId);
    const decidedAt = new Date();
    await this.decideOrThrow(consentId, { status: 'DECLINED', decidedAt });
    const updated = { ...consent, status: 'DECLINED' as const, decidedAt };
    await this.appendEvent(updated, 'DECLINED', decidedAt);
    return this.toResponse(updated, new Map());
  }

  /** Rút lại không cần quét mặt. Gọi lại khi đã rút thì trả nguyên trạng. */
  @Transactional()
  async revoke(userId: string, consentId: string): Promise<ConsentResponseDto> {
    const consent = await this.ownedOrThrow(userId, consentId);
    if (consent.status !== 'APPROVED') {
      throw new BusinessException('CONSENT_NOT_APPROVED', 'Chỉ rút lại được đồng ý đã ký', HttpStatus.CONFLICT);
    }
    if (consent.revokedAt === null) {
      consent.revokedAt = new Date();
      const { affected } = await this.consentRepo.update(
        { id: consentId, revokedAt: IsNull() },
        { revokedAt: consent.revokedAt }
      );
      // Hai lần rút chạy song song: lần thua không ghi thêm sự kiện.
      if (affected) await this.appendEvent(consent, 'REVOKED', consent.revokedAt);
    }
    return this.toResponse(consent, await this.accessStats([consentId]));
  }

  /** Đối tác đọc hồ sơ. Chỉ đọc được đồng ý của chính mình, còn hiệu lực và phủ phạm vi xin. */
  async readProfile(
    lender: LenderEntity,
    consentId: string,
    scope: CreditShareScope = 'SCORE'
  ): Promise<CreditProfileResponseDto> {
    const consent = await this.consentRepo.findOne({ where: { id: consentId, lenderId: lender.id } });
    if (!consent) {
      throw new BusinessException('CONSENT_NOT_FOUND', 'Không tìm thấy đồng ý chia sẻ', HttpStatus.NOT_FOUND);
    }
    const now = new Date();
    const error = consentAccessError(consent, scope, now);
    if (error) throw new BusinessException(error, ACCESS_ERROR_MESSAGES[error], HttpStatus.FORBIDDEN);

    const profile = await this.buildProfile(consent.userId, scope);
    await this.appendEvent(consent, 'ACCESSED', now);
    return { consentId, scope, ...profile, generatedAt: now.toISOString() };
  }

  private async buildProfile(
    userId: string,
    scope: CreditShareScope
  ): Promise<Omit<CreditProfileResponseDto, 'consentId' | 'scope' | 'generatedAt'>> {
    const user = await this.userRepo.findOneOrFail({ where: { id: userId } });
    const [row] = await this.consentRepo.query<Record<string, string>[]>(
      `SELECT
         count(*) FILTER (WHERE s.status = 'COMPLETED') AS completed,
         count(*) FILTER (WHERE s.status = 'COMPLETED' AND s.confirmed_at <= s.created_at + interval '7 days') AS fast,
         COALESCE(sum(COALESCE(s.actual_amount, s.amount)) FILTER (WHERE s.status = 'COMPLETED'), 0)::text AS paid,
         count(*) FILTER (WHERE s.status IN ('PENDING', 'AWAITING_CONFIRMATION')) AS open,
         COALESCE(sum(s.amount) FILTER (WHERE s.status IN ('PENDING', 'AWAITING_CONFIRMATION')), 0)::text AS open_amount,
         count(*) FILTER (WHERE s.status = 'REJECTED') AS rejected,
         (SELECT count(*) FROM group_members WHERE user_id = $1 AND left_at IS NULL) AS groups
       FROM settlements s JOIN group_members gm ON gm.id = s.payer_member_id
       WHERE gm.user_id = $1 AND s.created_at >= now() - interval '12 months'`,
      [userId]
    );
    const completed = Number(row.completed);
    const summary: CreditProfileSummaryDto = {
      windowMonths: 12,
      completedPayments: completed,
      completedWithin7DaysRatio: completed === 0 ? null : Math.round((Number(row.fast) / completed) * 100) / 100,
      totalPaidVnd: row.paid,
      openSettlements: Number(row.open),
      openAmountVnd: row.open_amount,
      rejectedSettlements: Number(row.rejected),
      activeGroups: Number(row.groups)
    };
    const base = {
      legalName: user.legalName ?? '',
      kycVerifiedAt: user.kycVerifiedAt?.toISOString() ?? '',
      accountCreatedAt: user.createdAt.toISOString(),
      summary
    };
    if (scope !== 'SCORE_AND_HISTORY_12M') return base;

    const months = await this.consentRepo.query<{ month: string; completed: string; paid: string }[]>(
      `SELECT to_char(date_trunc('month', s.confirmed_at AT TIME ZONE 'Asia/Ho_Chi_Minh'), 'YYYY-MM') AS month,
              count(*) AS completed, sum(COALESCE(s.actual_amount, s.amount))::text AS paid
         FROM settlements s JOIN group_members gm ON gm.id = s.payer_member_id
        WHERE gm.user_id = $1 AND s.status = 'COMPLETED' AND s.confirmed_at >= now() - interval '12 months'
        GROUP BY 1 ORDER BY 1`,
      [userId]
    );
    const history: CreditProfileMonthDto[] = months.map((m) => ({
      month: m.month,
      completedPayments: Number(m.completed),
      paidVnd: m.paid
    }));
    return { ...base, history };
  }

  /** Điều kiện `status = PENDING` trong UPDATE: hai lần quyết định song song thì lần sau không ghi đè. */
  private async decideOrThrow(consentId: string, changes: Partial<CreditShareConsentEntity>): Promise<void> {
    const { affected } = await this.consentRepo.update({ id: consentId, status: 'PENDING' }, changes);
    if (!affected) {
      throw new BusinessException('CONSENT_ALREADY_DECIDED', 'Yêu cầu này đã được xử lý', HttpStatus.CONFLICT);
    }
  }

  private async appendEvent(consent: CreditShareConsentEntity, type: ConsentEventType, at = new Date()): Promise<void> {
    const event = { consentId: consent.id, userId: consent.userId, lenderId: consent.lenderId, type, createdAt: at };
    await this.eventRepo.insert(this.eventRepo.create({ ...event, eventHash: consentEventHash(event) }));
  }

  private async accessStats(ids: string[]): Promise<Map<string, { count: number; last: Date }>> {
    if (ids.length === 0) return new Map();
    const rows = await this.eventRepo.query<{ consent_id: string; count: string; last: Date }[]>(
      `SELECT consent_id, count(*) AS count, max(created_at) AS last FROM consent_events
        WHERE consent_id = ANY($1::uuid[]) AND type = 'ACCESSED' GROUP BY consent_id`,
      [ids]
    );
    return new Map(rows.map((r) => [r.consent_id, { count: Number(r.count), last: r.last }]));
  }

  private async ownedOrThrow(userId: string, consentId: string): Promise<CreditShareConsentEntity> {
    const consent = await this.consentRepo.findOne({ where: { id: consentId, userId }, relations: { lender: true } });
    if (!consent) {
      throw new BusinessException('CONSENT_NOT_FOUND', 'Không tìm thấy yêu cầu chia sẻ', HttpStatus.NOT_FOUND);
    }
    return consent;
  }

  private async pendingOwnedOrThrow(userId: string, consentId: string): Promise<CreditShareConsentEntity> {
    const consent = await this.ownedOrThrow(userId, consentId);
    if (consent.status !== 'PENDING') {
      throw new BusinessException('CONSENT_ALREADY_DECIDED', 'Yêu cầu này đã được xử lý', HttpStatus.CONFLICT);
    }
    return consent;
  }

  private toResponse(
    c: CreditShareConsentEntity,
    stats: Map<string, { count: number; last: Date }>
  ): ConsentResponseDto {
    const now = new Date();
    const status =
      c.status !== 'APPROVED'
        ? c.status
        : c.revokedAt !== null
          ? 'REVOKED'
          : c.expiresAt !== null && c.expiresAt <= now
            ? 'EXPIRED'
            : 'APPROVED';
    const stat = stats.get(c.id);
    return {
      id: c.id,
      lenderName: c.lender?.name ?? '',
      lenderCode: c.lender?.code ?? '',
      scope: c.scope,
      purpose: c.purpose,
      durationDays: c.durationDays,
      status,
      createdAt: c.createdAt.toISOString(),
      expiresAt: c.expiresAt?.toISOString() ?? null,
      revokedAt: c.revokedAt?.toISOString() ?? null,
      consentHash: c.consentHash,
      accessCount: stat?.count ?? 0,
      lastAccessedAt: stat?.last.toISOString() ?? null
    };
  }
}
