import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BusinessException } from '../../common/exceptions/business.exception';
import { CreateShareChannelDto } from './dto/create-share-channel.dto';
import { UpdateShareChannelDto } from './dto/update-share-channel.dto';
import { ShareChannelEntity } from './entities/share-channel.entity';

/** Mobile mở đúng URL này trên máy người dùng — chặn các scheme có thể chạy mã hoặc đọc file. */
const BLOCKED_SCHEMES = ['javascript', 'data', 'file', 'vbscript'];

@Injectable()
export class ShareChannelsService {
  constructor(
    @InjectRepository(ShareChannelEntity)
    private readonly shareChannelRepo: Repository<ShareChannelEntity>
  ) {}

  /** `GET /share-channels` — bảng chọn chia sẻ của người dùng. */
  listEnabled(): Promise<ShareChannelEntity[]> {
    return this.shareChannelRepo.find({ where: { enabled: true }, order: { sortOrder: 'ASC' } });
  }

  /** Màn quản trị — hiện cả kênh đang tắt để bật lại được. */
  listAll(): Promise<ShareChannelEntity[]> {
    return this.shareChannelRepo.find({ order: { sortOrder: 'ASC' } });
  }

  async create(dto: CreateShareChannelDto): Promise<ShareChannelEntity> {
    if ((await this.shareChannelRepo.count({ where: { key: dto.key } })) > 0) {
      throw new BusinessException('SHARE_CHANNEL_KEY_EXISTS', 'Mã kênh đã tồn tại', HttpStatus.CONFLICT);
    }

    const channel = this.shareChannelRepo.create({
      key: dto.key,
      label: dto.label,
      iconUrl: dto.iconUrl ?? null,
      launchType: dto.launchType,
      urlTemplate: dto.urlTemplate ?? null,
      enabled: dto.enabled ?? true,
      sortOrder: dto.sortOrder ?? 0
    });

    return this.shareChannelRepo.save(this.validated(channel));
  }

  async update(id: string, dto: UpdateShareChannelDto): Promise<ShareChannelEntity> {
    const channel = await this.shareChannelRepo.findOne({ where: { id } });
    if (!channel) {
      throw new NotFoundException('Không tìm thấy kênh chia sẻ');
    }

    Object.assign(channel, dto);
    return this.shareChannelRepo.save(this.validated(channel));
  }

  /** Kiểm tra chéo trường sau khi đã gộp dữ liệu — class-validator không làm được phần này. */
  private validated(channel: ShareChannelEntity): ShareChannelEntity {
    if (channel.launchType === 'system_share') {
      channel.urlTemplate = null;
      return channel;
    }

    const template = channel.urlTemplate?.trim();
    if (!template) {
      throw new BusinessException('SHARE_CHANNEL_TEMPLATE_REQUIRED', 'Kiểu kênh này bắt buộc có mẫu URL');
    }

    const scheme = template.split(':')[0].trim().toLowerCase();
    if (BLOCKED_SCHEMES.includes(scheme)) {
      throw new BusinessException('SHARE_CHANNEL_SCHEME_NOT_ALLOWED', `Không cho phép scheme "${scheme}:"`);
    }

    if (channel.launchType === 'url_template' && !template.includes('{link}')) {
      throw new BusinessException('SHARE_CHANNEL_TEMPLATE_MISSING_LINK', 'Mẫu URL phải chứa {link}');
    }

    channel.urlTemplate = template;
    return channel;
  }
}
