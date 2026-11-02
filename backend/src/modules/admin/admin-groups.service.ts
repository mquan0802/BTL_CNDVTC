import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { escapeLikePattern } from 'src/modules/expenses/search/expense-search.util';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { pageByNewest } from './admin-pagination';
import { AdminGroupDto, AdminGroupPageDto } from './dto/admin-group.dto';
import { AdminListQueryDto } from './dto/admin-list-query.dto';

/** Danh sách nhóm cho màn quản trị — chỉ đọc (Mục 7.10). */
@Injectable()
export class AdminGroupsService {
  constructor(
    @InjectRepository(GroupEntity)
    private readonly groupRepo: Repository<GroupEntity>,
    @InjectRepository(GroupMemberEntity)
    private readonly memberRepo: Repository<GroupMemberEntity>
  ) {}

  async list(query: AdminListQueryDto): Promise<AdminGroupPageDto> {
    const qb = this.groupRepo.createQueryBuilder('g');

    if (query.q) {
      qb.where('unaccent(g.name) ILIKE unaccent(:q)', { q: `%${escapeLikePattern(query.q)}%` });
    }

    const page = await pageByNewest(qb, 'g', 'groups', query);
    const memberCounts = await this.countActiveMembers(page.rows.map((g) => g.id));

    return {
      items: page.rows.map((g) => this.toDto(g, memberCounts.get(g.id) ?? 0)),
      nextCursor: page.nextCursor
    };
  }

  private async countActiveMembers(groupIds: string[]): Promise<Map<string, number>> {
    if (groupIds.length === 0) return new Map();

    const rows = await this.memberRepo
      .createQueryBuilder('m')
      .select('m.groupId', 'groupId')
      .addSelect('COUNT(*)', 'count')
      .where('m.groupId IN (:...groupIds)', { groupIds })
      .andWhere('m.leftAt IS NULL')
      .groupBy('m.groupId')
      .getRawMany<{ groupId: string; count: string }>();

    return new Map(rows.map((r) => [r.groupId, Number(r.count)]));
  }

  private toDto(group: GroupEntity, memberCount: number): AdminGroupDto {
    return {
      id: group.id,
      name: group.name,
      status: group.status,
      currencyCode: group.currencyCode,
      createdBy: group.createdBy,
      memberCount,
      createdAt: group.createdAt
    };
  }
}
