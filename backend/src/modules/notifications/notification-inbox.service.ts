import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, IsNull, Repository } from 'typeorm';
// Cursor (thời điểm, id) dùng chung với danh sách khoản chi. Tên "SpentAt" là của chỗ dùng đầu tiên;
// với hộp thư, thời điểm đó là `createdAt`.
import {
  decodeSpentAtCursor as decodeCursor,
  encodeSpentAtCursor as encodeCursor
} from 'src/common/pagination/spent-at-cursor';
import { NotificationResponseDto } from './dto/notification.dto';
import { NotificationEntity } from './entities/notification.entity';

const toDto = (n: NotificationEntity): NotificationResponseDto => ({
  id: n.id,
  type: n.type,
  title: n.title,
  body: n.body,
  data: n.data,
  readAt: n.readAt ? n.readAt.toISOString() : null,
  createdAt: n.createdAt.toISOString()
});

@Injectable()
export class NotificationInboxService {
  constructor(@InjectRepository(NotificationEntity) private readonly repo: Repository<NotificationEntity>) {}

  /** Mới nhất trước. Con trỏ theo (createdAt, id) — `created_at` là timestamptz(3) nên cursor đi qua Date không sót dòng. */
  async list(
    userId: string,
    limit: number,
    cursorRaw?: string
  ): Promise<{ items: NotificationResponseDto[]; nextCursor: string | null }> {
    // Tên thuộc tính (createdAt), không phải tên cột — cùng lý do với ExpensesService.listExpenses.
    const qb = this.repo
      .createQueryBuilder('n')
      .where('n.userId = :userId', { userId })
      .orderBy('n.createdAt', 'DESC')
      .addOrderBy('n.id', 'DESC')
      .take(limit + 1);

    if (cursorRaw) {
      const cursor = decodeCursor(cursorRaw);
      qb.andWhere(
        new Brackets((b) =>
          b
            .where('n.createdAt < :at', { at: cursor.spentAt })
            .orWhere('n.createdAt = :at AND n.id < :id', { at: cursor.spentAt, id: cursor.id })
        )
      );
    }

    const rows = await qb.getMany();
    const page = rows.slice(0, limit);
    const last = page[page.length - 1];
    return {
      items: page.map(toDto),
      nextCursor: rows.length > limit ? encodeCursor(last.createdAt, last.id) : null
    };
  }

  // ponytail: đếm quét các dòng của một người qua IDX_notifications_user_created. Hộp thư của một người
  // không lớn; khi nào chậm thì thêm index một phần WHERE read_at IS NULL.
  unreadCount(userId: string): Promise<number> {
    return this.repo.count({ where: { userId, readAt: IsNull() } });
  }

  async markRead(userId: string, id: string): Promise<void> {
    // 404 cho cả "không tồn tại" lẫn "của người khác" — không lộ sự tồn tại của thông báo người khác.
    if (!(await this.repo.exists({ where: { id, userId } }))) {
      throw new NotFoundException('Không tìm thấy thông báo');
    }
    await this.repo.update({ id, userId, readAt: IsNull() }, { readAt: new Date() });
  }

  async markAllRead(userId: string): Promise<number> {
    const result = await this.repo.update({ userId, readAt: IsNull() }, { readAt: new Date() });
    return result.affected ?? 0;
  }
}
