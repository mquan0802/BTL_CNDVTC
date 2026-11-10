import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, Repository } from 'typeorm';
// Cursor (thời điểm, id) dùng chung với danh sách khoản chi và hộp thư; ở đây thời điểm là `createdAt`.
import {
  decodeSpentAtCursor as decodeCursor,
  encodeSpentAtCursor as encodeCursor
} from 'src/common/pagination/spent-at-cursor';
import {
  CreateFeedbackDto,
  FeedbackListResponseDto,
  FeedbackResponseDto,
  ListFeedbackQueryDto
} from './dto/feedback.dto';
import { FeedbackEntity } from './entities/feedback.entity';

const toDto = (f: FeedbackEntity): FeedbackResponseDto => ({
  id: f.id,
  rating: f.rating,
  tags: f.tags,
  message: f.message,
  createdAt: f.createdAt.toISOString(),
  user: { id: f.user.id, username: f.user.username, email: f.user.email }
});

@Injectable()
export class FeedbackService {
  constructor(@InjectRepository(FeedbackEntity) private readonly repo: Repository<FeedbackEntity>) {}

  async create(userId: string, dto: CreateFeedbackDto): Promise<FeedbackResponseDto> {
    const { id } = await this.repo.save(
      this.repo.create({ userId, rating: dto.rating, tags: dto.tags ?? [], message: dto.message ?? null })
    );
    return toDto(await this.repo.findOneOrFail({ where: { id }, relations: { user: true } }));
  }

  /** Mới nhất trước, lọc tùy chọn theo sao và/hoặc nhãn. Cursor theo (createdAt, id) như hộp thư thông báo. */
  async list(query: ListFeedbackQueryDto): Promise<FeedbackListResponseDto> {
    const limit = query.limit ?? 20;
    // `limit` chứ không `take`: ManyToOne không nhân dòng, khỏi để TypeORM chạy thêm truy vấn DISTINCT.
    const qb = this.repo
      .createQueryBuilder('f')
      .innerJoinAndSelect('f.user', 'u')
      .orderBy('f.createdAt', 'DESC')
      .addOrderBy('f.id', 'DESC')
      .limit(limit + 1);

    if (query.rating !== undefined) qb.andWhere('f.rating = :rating', { rating: query.rating });
    if (query.tag !== undefined) qb.andWhere('f.tags @> ARRAY[:tag]::text[]', { tag: query.tag });
    if (query.cursor) {
      const cursor = decodeCursor(query.cursor);
      qb.andWhere(
        new Brackets((b) =>
          b
            .where('f.createdAt < :at', { at: cursor.spentAt })
            .orWhere('f.createdAt = :at AND f.id < :id', { at: cursor.spentAt, id: cursor.id })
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
}
