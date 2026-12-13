import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, In, Repository, SelectQueryBuilder } from 'typeorm';
import { formatMoney } from 'src/common/money';
import { decodeSpentAtCursor, encodeSpentAtCursor } from 'src/common/pagination/spent-at-cursor';
import { ExpenseResponseDto, ExpenseShareResponseDto, SplitTypeDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpenseApprovalEntity } from 'src/modules/expenses/entities/expense-approval.entity';
import { ExpenseEntity, SplitType } from 'src/modules/expenses/entities/expense.entity';
import { escapeLikePattern } from './expense-search.util';

export interface ExpenseFilter {
  from?: Date;
  to?: Date;
  categoryIds?: string[];
  paidByMemberIds?: string[];
  sharedByMemberIds?: string[];
  statuses?: ('ACTIVE' | 'LOCKED' | 'PENDING_APPROVAL' | 'REJECTED')[];
  q?: string;
}

export interface PageRequest {
  limit: number;
  cursor?: string;
}

export interface ExpenseSearchResult {
  items: ExpenseResponseDto[];
  nextCursor: string | null;
  totalAmount: string;
  totalCount: number;
}

@Injectable()
export class ExpenseSearchService {
  constructor(@InjectRepository(ExpenseEntity) private readonly expenseRepo: Repository<ExpenseEntity>) {}

  // G4-2 dùng lại để xuất bảng kê theo đúng bộ lọc đang áp dụng.
  async search(groupId: string, filter: ExpenseFilter, page: PageRequest): Promise<ExpenseSearchResult> {
    const qb = this.applyFilters(
      this.expenseRepo.createQueryBuilder('e').leftJoinAndSelect('e.shares', 'shares'),
      groupId,
      filter
    );

    qb.orderBy('e.spentAt', 'DESC')
      .addOrderBy('e.id', 'DESC')
      .take(page.limit + 1);

    if (page.cursor) {
      const cursor = decodeSpentAtCursor(page.cursor);
      qb.andWhere(
        new Brackets((q) => {
          q.where('e.spentAt < :cursorSpentAt', { cursorSpentAt: cursor.spentAt }).orWhere(
            new Brackets((qq) => {
              qq.where('e.spentAt = :cursorSpentAt', { cursorSpentAt: cursor.spentAt }).andWhere('e.id < :cursorId', {
                cursorId: cursor.id
              });
            })
          );
        })
      );
    }

    const rows = await qb.getMany();
    const hasMore = rows.length > page.limit;
    const items = hasMore ? rows.slice(0, page.limit) : rows;

    let nextCursor: string | null = null;
    if (hasMore) {
      const last = items[items.length - 1];
      nextCursor = encodeSpentAtCursor(last.spentAt, last.id);
    }

    // Không join `shares` ở đây: SUM(e.amount) qua join sẽ nhân theo số dòng share.
    const aggQb = this.applyFilters(this.expenseRepo.createQueryBuilder('e'), groupId, filter);
    const agg = await aggQb
      .select('COALESCE(SUM(e.amount), 0)', 'sum')
      .addSelect('COUNT(*)', 'count')
      .getRawOne<{ sum: string; count: string }>();

    const approvals = items.length
      ? await this.expenseRepo.manager.find(ExpenseApprovalEntity, {
          where: { expenseId: In(items.map((e) => e.id)) },
          order: { groupMemberId: 'ASC' }
        })
      : [];

    return {
      items: items.map((e) =>
        this.toResponse(
          e,
          approvals.filter((a) => a.expenseId === e.id)
        )
      ),
      nextCursor,
      totalAmount: formatMoney(BigInt(agg?.sum ?? '0')),
      totalCount: parseInt(agg?.count ?? '0', 10)
    };
  }

  async *streamAll(groupId: string, filter: ExpenseFilter): AsyncIterable<ExpenseResponseDto> {
    let cursor: string | undefined;
    for (;;) {
      const page = await this.search(groupId, filter, { limit: 200, cursor });
      for (const item of page.items) yield item;
      if (!page.nextCursor) break;
      cursor = page.nextCursor;
    }
  }

  private applyFilters(
    qb: SelectQueryBuilder<ExpenseEntity>,
    groupId: string,
    filter: ExpenseFilter
  ): SelectQueryBuilder<ExpenseEntity> {
    qb.where('e.groupId = :groupId', { groupId }).andWhere('e.status != :deleted', { deleted: 'DELETED' });

    if (filter.statuses?.length) {
      qb.andWhere('e.status IN (:...statuses)', { statuses: filter.statuses });
    }
    if (filter.from) {
      qb.andWhere('e.spentAt >= :from', { from: filter.from });
    }
    if (filter.to) {
      qb.andWhere('e.spentAt <= :to', { to: filter.to });
    }
    if (filter.categoryIds?.length) {
      qb.andWhere('e.categoryId IN (:...categoryIds)', { categoryIds: filter.categoryIds });
    }
    if (filter.paidByMemberIds?.length) {
      qb.andWhere('e.paidByMemberId IN (:...paidByMemberIds)', { paidByMemberIds: filter.paidByMemberIds });
    }
    if (filter.sharedByMemberIds?.length) {
      qb.andWhere(
        'EXISTS (SELECT 1 FROM expense_shares es WHERE es.expense_id = e.id AND es.group_member_id IN (:...sharedByMemberIds))',
        { sharedByMemberIds: filter.sharedByMemberIds }
      );
    }
    if (filter.q) {
      const pattern = `%${escapeLikePattern(filter.q)}%`;
      qb.andWhere(
        new Brackets((b) => {
          b.where('unaccent(e.title) ILIKE unaccent(:q)', { q: pattern }).orWhere(
            'unaccent(e.description) ILIKE unaccent(:q)',
            { q: pattern }
          );
        })
      );
    }

    return qb;
  }

  private toResponse(e: ExpenseEntity, approvals: ExpenseApprovalEntity[]): ExpenseResponseDto {
    return {
      id: e.id,
      groupId: e.groupId,
      title: e.title,
      description: e.description,
      amount: e.amount,
      paidByMemberId: e.paidByMemberId,
      createdByUserId: e.createdBy,
      spentAt: e.spentAt,
      categoryId: e.categoryId,
      receiptUrl: e.receiptUrl,
      status: e.status,
      splitType: this.toSplitTypeDto(e.splitType),
      version: e.version,
      shares: (e.shares ?? []).map((s): ExpenseShareResponseDto => ({
        groupMemberId: s.groupMemberId,
        amount: s.amount
      })),
      approvals: approvals.map((a) => ({
        memberId: a.groupMemberId,
        decision: a.decision,
        reason: a.reason,
        decidedAt: a.decidedAt
      })),
      createdAt: e.createdAt,
      updatedAt: e.updatedAt
    };
  }

  private toSplitTypeDto(splitType: SplitType): SplitTypeDto {
    return SplitTypeDto[splitType];
  }
}
