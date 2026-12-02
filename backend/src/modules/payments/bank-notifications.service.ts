import { HttpStatus, Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { IsNull, QueryFailedError, Raw, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { findReferenceCode, parseBankNotification } from './bank-rule-parser';
import { BankEventFailure, BankEventOutcome } from './constants/bank-event.constant';
import { BankNotificationDto } from './dto/bank-notification.dto';
import { BankRuleEntity } from './entities/bank-rule.entity';
import { WebhookEventEntity } from './entities/webhook-event.entity';
import { bankEventFingerprint, isTimestampFresh, verifyBankNotificationSignature } from './listener-signature';
import { ListenerDevicesService } from './listener-devices.service';
import { ReconciliationService } from './reconciliation.service';

/** Một yêu cầu đúng như controller nhận — header có thể thiếu; `rawBody` là bytes gốc đã ký. */
export interface IncomingBankNotification {
  deviceId: string | undefined;
  timestamp: string | undefined;
  signature: string | undefined;
  rawBody: Buffer;
  body: BankNotificationDto;
}

/**
 * Cổng nhận sự kiện ngân hàng (spec cổng lắng nghe, Mục 4.2–4.4, 10.2).
 *
 * Cố ý KHÔNG có `@Transactional()` ở đây: dòng `webhook_events` phải được ghi và commit TRƯỚC,
 * NGOÀI transaction đối soát — bằng chứng phải sống sót kể cả khi đối soát rollback.
 */
@Injectable()
export class BankNotificationsService {
  private readonly logger = new Logger(BankNotificationsService.name);

  constructor(
    @InjectRepository(WebhookEventEntity) private readonly webhookEventRepo: Repository<WebhookEventEntity>,
    @InjectRepository(BankRuleEntity) private readonly bankRuleRepo: Repository<BankRuleEntity>,
    private readonly listenerDevicesService: ListenerDevicesService,
    private readonly reconciliationService: ReconciliationService
  ) {}

  /**
   * Bốn lớp theo đúng thứ tự Mục 4.3. Lớp 0–2 hỏng thì ném 401; chỉ ghi bằng chứng khi yêu cầu đến từ một thiết
   * bị có thật (xem `reject`). Việc dọn chạy sau lớp chữ ký để yêu cầu rác không kích được câu UPDATE toàn bảng.
   */
  async receive(input: IncomingBankNotification): Promise<BankEventOutcome> {
    // Lớp 0 — cơ chế DUY NHẤT làm cho nút Thu hồi thiết bị có tác dụng (Mục 4.3). Hai mã riêng vì
    // máy xử lý ngược nhau (Mục 12.4): không biết thiết bị thì tự đăng ký mới; bị thu hồi thì không.
    const device = await this.listenerDevicesService.findById(input.deviceId);
    if (!device) return this.reject(input, BankEventFailure.UNKNOWN_DEVICE, 'Máy chủ không biết thiết bị này');
    if (device.revokedAt) return this.reject(input, BankEventFailure.DEVICE_REVOKED, 'Thiết bị đã bị thu hồi');

    // Lớp 1 — chữ ký là thứ duy nhất chứng minh ai gửi (endpoint không JWT).
    const secret = this.listenerDevicesService.secretFor(device.id);
    if (!verifyBankNotificationSignature(secret, input.timestamp ?? '', input.rawBody, input.signature)) {
      // KHÔNG ghi chữ ký hay nội dung thông báo vào log.
      this.logger.warn(`Chữ ký sai từ thiết bị ${device.id}`);
      return this.reject(input, BankEventFailure.BAD_SIGNATURE, 'Chữ ký không hợp lệ');
    }
    await this.listenerDevicesService.touch(device.id);
    await this.sweepRetention();

    // Lớp 2 — so X-Timestamp (lúc ký lần gửi này), không bao giờ so postedAt.
    if (!isTimestampFresh(input.timestamp, Date.now())) {
      return this.reject(
        input,
        BankEventFailure.STALE_TIMESTAMP,
        'Giờ trên máy lệch quá 5 phút so với máy chủ — bật giờ tự động trong cài đặt'
      );
    }

    // Lớp 3 — trùng khoá chỉ là "đã xử lý" khi processed_at đã có.
    const event = await this.insertOrLoad(input, device.id);
    if (event.processedAt !== null) return 'DUPLICATE';
    return this.process(event, await this.listenerDevicesService.linkedUserIds(device.id));
  }

  /** Dùng chung cho đường nhận, đường máy gửi lại và nút Xử lý lại của admin (Mục 4.3, 10.2). */
  async process(event: WebhookEventEntity, deviceUserIds: string[]): Promise<BankEventOutcome> {
    const rules = await this.bankRuleRepo.find({
      where: { packageName: event.rawPayload.pkg, enabled: true },
      order: { createdAt: 'ASC' }
    });
    const parsed = parseBankNotification(event.rawPayload.rawText ?? '', rules);
    if (parsed === null) {
      // Mã tham chiếu là của chính hệ thống → đây là giao dịch thật, quy tắc sai. Giữ rawText (QĐ-L).
      await this.webhookEventRepo.update(
        { id: event.id, processedAt: IsNull() },
        { failureReason: BankEventFailure.PARSE_FAILED }
      );
      return 'PARSE_FAILED';
    }
    return this.reconciliationService.reconcile(event.id, parsed, deviceUserIds);
  }

  /**
   * Người trả và người nhận của thanh toán mang mã trong thông báo — máy dùng để chỉ hiện dòng nhật
   * ký cho đúng tài khoản liên quan (Mục 12.2). Không cần biết hướng tiền: trả cả hai, máy lọc theo
   * tài khoản đang đăng nhập. Mã không tra ra thanh toán thì rỗng.
   *
   * Chỉ trả những bên ĐANG GẮN vào chính thiết bị gửi: máy chỉ cần biết tài khoản của nó, và trả cả bên
   * kia thì ai đoán trúng một mã cũng biết được id người dùng của thanh toán người khác.
   */
  async partyUserIds(rawText: string, deviceId: string): Promise<string[]> {
    const refCode = findReferenceCode(rawText);
    if (!refCode) return [];
    const rows = await this.webhookEventRepo.query<{ user_id: string }[]>(
      `SELECT gm.user_id
       FROM payment_intents pi
       JOIN settlements s ON s.id = pi.settlement_id
       JOIN group_members gm ON gm.id IN (s.payer_member_id, s.payee_member_id)
       JOIN listener_device_users l ON l.user_id = gm.user_id AND l.device_id = $2
       WHERE pi.ref_code = $1`,
      [refCode, deviceId]
    );
    return [...new Set(rows.map((r) => r.user_id))];
  }

  /** Huy hiệu đỏ trên từng dòng của màn Cấu hình ngân hàng (Mục 10.2). Một câu GROUP BY. */
  async countPendingParseFailuresByPackage(): Promise<Map<string, number>> {
    const rows = await this.webhookEventRepo.query<{ pkg: string; count: string }[]>(
      `SELECT raw_payload ->> 'pkg' AS pkg, COUNT(*) AS count
       FROM webhook_events
       WHERE processed_at IS NULL AND failure_reason = $1
       GROUP BY 1`,
      [BankEventFailure.PARSE_FAILED]
    );
    return new Map(rows.map((r) => [r.pkg, Number(r.count)]));
  }

  /** Sự kiện chưa parse được của một gói, kèm rawText thật — chính là mẫu mới ngân hàng vừa đổi sang. */
  findPendingParseFailures(packageName: string): Promise<WebhookEventEntity[]> {
    return this.webhookEventRepo.find({
      where: {
        processedAt: IsNull(),
        failureReason: BankEventFailure.PARSE_FAILED,
        rawPayload: Raw((alias) => `${alias} ->> 'pkg' = :pkg`, { pkg: packageName })
      },
      order: { receivedAt: 'ASC' }
    });
  }

  /**
   * Nút Xử lý lại (Mục 10.2): chạy lại đúng đường `process` cho từng sự kiện, bằng quy tắc hiện
   * tại. An toàn tự nhiên — máy trạng thái và khoá dòng trong đối soát gánh phần khó. Một sự
   * kiện lỗi hạ tầng không chặn các sự kiện còn lại.
   */
  async reprocessParseFailures(
    packageName: string
  ): Promise<{ total: number; outcomes: Partial<Record<BankEventOutcome | 'ERROR', number>> }> {
    const events = await this.findPendingParseFailures(packageName);
    const outcomes: Partial<Record<BankEventOutcome | 'ERROR', number>> = {};
    for (const event of events) {
      let outcome: BankEventOutcome | 'ERROR';
      try {
        // Liên kết HIỆN TẠI của thiết bị: tài khoản đã gỡ khỏi máy từ lúc nhận thì không còn được đối soát.
        const userIds = await this.listenerDevicesService.linkedUserIds(event.rawPayload.deviceId);
        outcome = userIds.length === 0 ? 'NOT_OWNER' : await this.process(event, userIds);
      } catch (error) {
        this.logger.error(`Xử lý lại sự kiện ${event.id} thất bại: ${(error as Error).message}`);
        outcome = 'ERROR';
      }
      outcomes[outcome] = (outcomes[outcome] ?? 0) + 1;
    }
    return { total: events.length, outcomes };
  }

  /**
   * Mục 6.2: số sự kiện tiền vào/ra chạm một thanh toán đã kết thúc — màn chi tiết hiện cảnh báo
   * thay vì hệ thống tự đổi trạng thái. Tra MỌI mã của thanh toán, kể cả mã đã thu hồi.
   */
  async countSettlementWarnings(settlementId: string): Promise<number> {
    const [{ count }] = await this.webhookEventRepo.query<{ count: string }[]>(
      `SELECT COUNT(*) AS count
       FROM webhook_events
       WHERE failure_reason = $2
         AND ref_code IN (SELECT ref_code FROM payment_intents WHERE settlement_id = $1)`,
      [settlementId, BankEventFailure.SETTLEMENT_ALREADY_FINAL]
    );
    return Number(count);
  }

  /** Khoá do server tự tính từ thân đã ký — không tin `X-Idempotency-Key`. */
  private async insertOrLoad(input: IncomingBankNotification, deviceId: string): Promise<WebhookEventEntity> {
    const { pkg, rawText, postedAt } = input.body;
    const idempotencyKey = bankEventFingerprint(pkg, rawText, postedAt);
    try {
      return await this.webhookEventRepo.save(
        this.webhookEventRepo.create({
          idempotencyKey,
          refCode: findReferenceCode(rawText) ?? '',
          rawPayload: { pkg, rawText, postedAt, deviceId },
          signature: input.signature ?? '',
          processedAt: null,
          failureReason: null
        })
      );
    } catch (error) {
      // INSERT trước rồi bắt lỗi trùng — SELECT rồi INSERT có khe hở cho hai yêu cầu đồng thời (Mục 4.3).
      if (!this.isIdempotencyKeyViolation(error)) throw error;
      return this.webhookEventRepo.findOneOrFail({ where: { idempotencyKey } });
    }
  }

  /**
   * Ghi bằng chứng (khoá NULL — xem migration ExtendWebhookEvents) rồi ném 401 kèm mã để máy biết làm gì.
   * UNKNOWN_DEVICE / BAD_SIGNATURE thì KHÔNG ghi: endpoint công khai, ai cũng gửi được — ghi dòng cho mọi yêu cầu
   * rác là để người lạ lấp bảng webhook_events. Chỉ log (không lộ chữ ký/nội dung).
   */
  private async reject(input: IncomingBankNotification, reason: BankEventFailure, message: string): Promise<never> {
    if (reason === BankEventFailure.UNKNOWN_DEVICE || reason === BankEventFailure.BAD_SIGNATURE) {
      if (reason === BankEventFailure.UNKNOWN_DEVICE) {
        this.logger.warn(`Thiết bị không xác định: ${(input.deviceId ?? '').slice(0, 64)}`);
      }
      throw new BusinessException(reason, message, HttpStatus.UNAUTHORIZED);
    }
    await this.webhookEventRepo.save(
      this.webhookEventRepo.create({
        idempotencyKey: null,
        refCode: findReferenceCode(input.body.rawText) ?? '',
        rawPayload: {
          pkg: input.body.pkg,
          rawText: input.body.rawText,
          postedAt: input.body.postedAt,
          deviceId: input.deviceId ?? ''
        },
        signature: (input.signature ?? '').slice(0, 255),
        processedAt: null,
        failureReason: reason
      })
    );
    throw new BusinessException(reason, message, HttpStatus.UNAUTHORIZED);
  }

  /**
   * QĐ-L + Mục 2.4: xoá `rawText` của sự kiện đã xử lý quá 48 giờ, và của MỌI sự kiện quá 30
   * ngày. Sự kiện chưa xử lý giữ nguyên văn bản — đó là thứ admin cần để sửa quy tắc rồi xử lý lại.
   *
   * ponytail: dọn ngay trong luồng thay vì cron. Nếu câu UPDATE này làm chậm đường tiền, chuyển
   * sang @nestjs/schedule. Lỗi ở đây không bao giờ được chặn đường tiền — chỉ cảnh báo.
   */
  private async sweepRetention(): Promise<void> {
    try {
      await this.webhookEventRepo.query(
        `UPDATE webhook_events
         SET raw_payload = raw_payload - 'rawText'
         WHERE raw_payload ->> 'rawText' IS NOT NULL
           AND ((processed_at IS NOT NULL AND processed_at < now() - interval '48 hours')
                OR received_at < now() - interval '30 days')`
      );
    } catch (error) {
      this.logger.warn(`Không dọn được nội dung thông báo cũ: ${(error as Error).message}`);
    }
  }

  private isIdempotencyKeyViolation(error: unknown): boolean {
    const driver =
      error instanceof QueryFailedError ? (error.driverError as { code?: string; constraint?: string }) : undefined;
    return driver?.code === '23505' && driver.constraint === 'UQ_webhook_events_idempotency_key';
  }
}
