import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { AppendLedgerEntry } from './interfaces/append-ledger-entry.interface';
import { LedgerEntryEntity } from './entities/ledger-entry.entity';
import { LedgerPageResponseDto } from './dto/ledger-entry-response.dto';

@Injectable()
export class LedgerService {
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
