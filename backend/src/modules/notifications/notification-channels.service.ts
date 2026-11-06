import { HttpStatus, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { CHANNEL_ADAPTERS, ChannelAdapter } from './channels/channel-adapter.interface';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import { CreateNotificationChannelDto, UpdateNotificationChannelDto } from './dto/notification-channel.dto';
import { NotificationChannelEntity } from './entities/notification-channel.entity';

@Injectable()
export class NotificationChannelsService {
  constructor(
    @InjectRepository(NotificationChannelEntity) private readonly repo: Repository<NotificationChannelEntity>,
    @Inject(CHANNEL_ADAPTERS) private readonly adapters: ChannelAdapter[]
  ) {}

  /** Cho màn cài đặt của người dùng. */
  listEnabled(): Promise<NotificationChannelEntity[]> {
    return this.repo.find({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  }

  /** Cho màn quản trị — hiện cả kênh đang tắt để bật lại được. */
  listAll(): Promise<NotificationChannelEntity[]> {
    return this.repo.find({ order: { sortOrder: 'ASC' } });
  }

  async create(dto: CreateNotificationChannelDto): Promise<NotificationChannelEntity> {
    // QĐ-10: không hứa suông. Thêm một dòng chỉ có nghĩa khi mã có adapter khớp `key`.
    if (!this.adapters.some((adapter) => adapter.key === dto.key)) {
      throw new BusinessException(
        NotificationErrorCode.CHANNEL_NO_ADAPTER,
        `Chưa có adapter cho kênh ${dto.key} trong mã nguồn nên chưa thể thêm`
      );
    }
    if ((await this.repo.count({ where: { key: dto.key } })) > 0) {
      throw new BusinessException(NotificationErrorCode.CHANNEL_KEY_EXISTS, 'Mã kênh đã tồn tại', HttpStatus.CONFLICT);
    }
    return this.repo.save(
      this.repo.create({ key: dto.key, label: dto.label, enabled: dto.enabled ?? true, sortOrder: dto.sortOrder ?? 0 })
    );
  }

  async update(id: string, dto: UpdateNotificationChannelDto): Promise<NotificationChannelEntity> {
    const channel = await this.repo.findOne({ where: { id } });
    if (!channel) throw new NotFoundException('Không tìm thấy kênh thông báo');
    if (dto.label !== undefined) channel.label = dto.label;
    if (dto.enabled !== undefined) channel.enabled = dto.enabled;
    if (dto.sortOrder !== undefined) channel.sortOrder = dto.sortOrder;
    return this.repo.save(channel);
  }
}
