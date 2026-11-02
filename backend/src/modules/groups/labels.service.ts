import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { CreateGroupLabelDto } from './dto/create-group-label.dto';
import { UpdateGroupLabelDto } from './dto/update-group-label.dto';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { GroupsService } from './groups.service';

@Injectable()
export class LabelsService {
  constructor(
    @InjectRepository(GroupLabelEntity) private readonly labelRepo: Repository<GroupLabelEntity>,
    @InjectRepository(GroupLabelMapEntity) private readonly labelMapRepo: Repository<GroupLabelMapEntity>,
    private readonly groupsService: GroupsService
  ) {}

  async listLabels(ownerId: string): Promise<GroupLabelEntity[]> {
    return this.labelRepo.find({ where: { ownerId }, order: { createdAt: 'ASC' } });
  }

  async createLabel(ownerId: string, dto: CreateGroupLabelDto): Promise<GroupLabelEntity> {
    await this.assertTitleAvailable(ownerId, dto.title);
    const label = this.labelRepo.create({
      ownerId,
      title: dto.title,
      icon: dto.icon ?? null,
      color: dto.color ?? null
    });
    return this.labelRepo.save(label);
  }

  async updateLabel(ownerId: string, labelId: string, dto: UpdateGroupLabelDto): Promise<GroupLabelEntity> {
    const label = await this.findOwnedLabel(ownerId, labelId);
    if (dto.title !== undefined && dto.title !== label.title) {
      await this.assertTitleAvailable(ownerId, dto.title, labelId);
      label.title = dto.title;
    }
    if (dto.icon !== undefined) label.icon = dto.icon;
    if (dto.color !== undefined) label.color = dto.color;
    return this.labelRepo.save(label);
  }

  async deleteLabel(ownerId: string, labelId: string): Promise<void> {
    await this.findOwnedLabel(ownerId, labelId);
    // The FK cascade removes this label's mapping rows without touching groups.
    await this.labelRepo.delete({ id: labelId, ownerId });
  }

  async addLabelToGroup(ownerId: string, groupId: string, labelId: string): Promise<GroupLabelEntity> {
    const label = await this.findOwnedLabel(ownerId, labelId);
    // Nhãn là dữ liệu cá nhân, phi tài chính: nhóm lưu trữ vẫn gắn/bỏ nhãn được, chỉ cần nhóm tồn tại.
    await this.groupsService.findGroupOrThrow(groupId);
    await this.labelMapRepo.upsert({ groupLabelId: labelId, groupId }, ['groupLabelId', 'groupId']);
    return label;
  }

  async removeLabelFromGroup(ownerId: string, groupId: string, labelId: string): Promise<void> {
    await this.findOwnedLabel(ownerId, labelId);
    await this.labelMapRepo.delete({ groupLabelId: labelId, groupId });
  }

  private async findOwnedLabel(ownerId: string, labelId: string): Promise<GroupLabelEntity> {
    const label = await this.labelRepo.findOne({ where: { id: labelId, ownerId } });
    if (!label) throw new NotFoundException('Không tìm thấy nhãn');
    return label;
  }

  private async assertTitleAvailable(ownerId: string, title: string, exceptId?: string): Promise<void> {
    const existing = await this.labelRepo.findOne({ where: { ownerId, title } });
    if (existing && existing.id !== exceptId) {
      throw new ConflictException('Bạn đã có nhãn cùng tên');
    }
  }
}
