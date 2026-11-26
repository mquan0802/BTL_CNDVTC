import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { QueryFailedError, Repository } from 'typeorm';
import { GroupsService } from 'src/modules/groups/groups.service';
import { ExpenseCategoryResponseDto, SaveExpenseCategoryDto } from './dto/expense-category.dto';
import { ExpenseCategoryEntity } from './entities/expense-category.entity';

/**
 * Danh mục khoản chi của một nhóm — trưởng nhóm quản lý (quyền kiểm ở controller), khoản chi gắn tùy chọn.
 * Xóa danh mục: FK `ON DELETE SET NULL` đưa khoản chi và lịch định kỳ về "không danh mục"; trigger revision
 * trên `expenses` vẫn chạy với cập nhật do FK nên máy tự đồng bộ lại.
 */
@Injectable()
export class ExpenseCategoriesService {
  constructor(
    @InjectRepository(ExpenseCategoryEntity) private readonly repo: Repository<ExpenseCategoryEntity>,
    private readonly groupsService: GroupsService
  ) {}

  async list(groupId: string): Promise<ExpenseCategoryResponseDto[]> {
    const rows = await this.repo.find({ where: { groupId } });
    return rows.map(toResponse).sort((a, b) => a.name.localeCompare(b.name, 'vi'));
  }

  async create(groupId: string, dto: SaveExpenseCategoryDto): Promise<ExpenseCategoryResponseDto> {
    await this.groupsService.assertGroupWritable(groupId);
    return toResponse(await this.saveUnique(this.repo.create({ groupId, name: dto.name })));
  }

  async update(groupId: string, id: string, dto: SaveExpenseCategoryDto): Promise<ExpenseCategoryResponseDto> {
    await this.groupsService.assertGroupWritable(groupId);
    const category = await this.findInGroup(groupId, id);
    category.name = dto.name;
    return toResponse(await this.saveUnique(category));
  }

  async remove(groupId: string, id: string): Promise<void> {
    await this.groupsService.assertGroupWritable(groupId);
    await this.repo.remove(await this.findInGroup(groupId, id));
  }

  private async findInGroup(groupId: string, id: string): Promise<ExpenseCategoryEntity> {
    const category = await this.repo.findOne({ where: { id, groupId } });
    if (!category) throw new NotFoundException('Không tìm thấy danh mục');
    return category;
  }

  /** Dựa vào UNIQUE (group_id, name) thay vì đọc trước rồi ghi — không lọt khi hai yêu cầu chạy song song. */
  private async saveUnique(category: ExpenseCategoryEntity): Promise<ExpenseCategoryEntity> {
    try {
      return await this.repo.save(category);
    } catch (error) {
      const driver =
        error instanceof QueryFailedError ? (error.driverError as { code?: string; constraint?: string }) : null;
      if (driver?.code === '23505' && driver.constraint === 'UQ_expense_categories_group_name') {
        throw new ConflictException('Nhóm đã có danh mục cùng tên');
      }
      throw error;
    }
  }
}

function toResponse(c: ExpenseCategoryEntity): ExpenseCategoryResponseDto {
  return { id: c.id, name: c.name };
}
