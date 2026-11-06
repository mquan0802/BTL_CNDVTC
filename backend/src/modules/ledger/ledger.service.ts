import { Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { runOnTransactionCommit } from 'typeorm-transactional';
import { AppendLedgerEntry } from './interfaces/append-ledger-entry.interface';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { LedgerPageResponseDto } from './dto/ledger-entry-response.dto';

@Injectable()
export class LedgerService {
  private readonly logger = new Logger(LedgerService.name);

  constructor(
    @InjectRepository(LedgerEntryEntity)
    private readonly ledgerRepo: Repository<LedgerEntryEntity>
  ) {}

  /**
   * Ghi một bản ghi nhật ký mới (append-only).
   * Không có phương thức update hay delete — QT-10.
   */
  async append(payload: AppendLedgerEntry): Promise<LedgerEntryEntity> {
    const entry = this.ledgerRepo.create({
      groupId: payload.groupId,
      actorUserId: payload.actorUserId,
      action: payload.action,
      targetType: payload.targetType,
      targetId: payload.targetId,
      beforeData: payload.beforeData ?? null,
      afterData: payload.afterData ?? null
    });
    return this.ledgerRepo.save(entry);
  }

  /**
   * Ghi nhật ký "cứ cố mà không chặn luồng chính". Ghi log là tác dụng phụ
   * của thao tác nghiệp vụ, không phải điều kiện để thao tác đó thành công —
   * nếu `append` lỗi (VD mất kết nối DB tạm thời), nghiệp vụ chính vẫn phải
   * hoàn tất bình thường. Dùng ở mọi nơi gọi ledger từ code nghiệp vụ
   * (groups, ownership...); subscriber tự động cũng gọi qua đây thay vì tự
   * bắt lỗi riêng.
   */
  appendSafe(payload: AppendLedgerEntry): void {
    this.append(payload).catch((error: unknown) => {
      this.logger.error(`Ghi nhật ký thất bại (action=${payload.action}, groupId=${payload.groupId})`, error);
    });
  }

  /**
   * Ghi nhật ký SAU KHI transaction nghiệp vụ commit thành công, và không bao
   * giờ làm hỏng nghiệp vụ nếu ghi lỗi. Khác `append` (ghi chung transaction —
   * một câu lệnh lỗi sẽ làm cả transaction Postgres hỏng) và khác `appendSafe`
   * dùng trần (vẫn chạy trong transaction hiện tại).
   *
   * `runOnTransactionCommit` ném lỗi khi gọi ngoài `@Transactional()` — khi đó
   * không có transaction nào để chờ nên ghi ngay.
   *
   * Đánh đổi: nghiệp vụ commit rồi mà nhật ký lỗi thì mất sự kiện (chỉ có
   * log). Hướng xử lý về sau: queue có retry / outbox (xem spec G1-6, Mục 10).
   */
  appendAfterCommit(payload: AppendLedgerEntry): void {
    try {
      runOnTransactionCommit(() => this.appendSafe(payload));
    } catch {
      this.appendSafe(payload);
    }
  }

  /**
   * Trả về toàn bộ nhật ký của nhóm (có phân trang).
   * Mọi thành viên đều được đọc — không lọc theo actorId (QT-10).
   */
  async findAll(groupId: string, limit: number, offset: number): Promise<LedgerPageResponseDto> {
    const [items, total] = await this.ledgerRepo.findAndCount({
      where: { groupId },
      order: { createdAt: 'DESC' },
      take: limit,
      skip: offset
    });

    return { items, total, limit, offset };
  }
}
