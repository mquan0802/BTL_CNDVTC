import { Injectable } from '@nestjs/common';
import { InjectDataSource, InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { NotificationErrorCode } from './constants/notification-error-code.constant';
import { NOTIFICATION_TYPE_KEYS, isMandatory } from './constants/notification-type.constant';
import {
  NotificationSettingsResponseDto,
  RegisterDeviceTokenDto,
  UpdateNotificationSettingsDto
} from './dto/notification.dto';
import { NotificationPreferenceEntity } from './entities/notification-preference.entity';
import { NotificationChannelsService } from './notification-channels.service';

@Injectable()
export class NotificationSettingsService {
  constructor(
    @InjectRepository(NotificationPreferenceEntity)
    private readonly prefRepo: Repository<NotificationPreferenceEntity>,
    @InjectDataSource() private readonly ds: DataSource,
    private readonly channels: NotificationChannelsService
  ) {}

  /**
   * Ma trận (kênh đang bật × loại). KHÔNG CÓ DÒNG nghĩa là mặc định (bật), nên người dùng mới có 0 dòng
   * trong DB mà vẫn thấy đủ công tắc. Loại bắt buộc luôn hiện enabled + mandatory.
   */
  async getSettings(userId: string): Promise<NotificationSettingsResponseDto> {
    const [channels, prefs] = await Promise.all([
      this.channels.listEnabled(),
      this.prefRepo.find({ where: { userId } })
    ]);
    const stored = new Map(prefs.map((p) => [`${p.channelKey}:${p.type}`, p.enabled]));

    return {
      channels: channels.map((c) => ({ key: c.key, label: c.label })),
      items: channels.flatMap((c) =>
        NOTIFICATION_TYPE_KEYS.map((type) => ({
          channelKey: c.key,
          type,
          mandatory: isMandatory(type),
          enabled: isMandatory(type) || (stored.get(`${c.key}:${type}`) ?? true)
        }))
      )
    };
  }

  async updateSettings(userId: string, dto: UpdateNotificationSettingsDto): Promise<void> {
    // Cùng cặp (kênh, loại) hai lần trong một yêu cầu → bản cuối thắng. Không dedupe thì Postgres từ chối
    // "ON CONFLICT DO UPDATE command cannot affect row a second time".
    const unique = new Map(dto.items.map((item) => [`${item.channelKey}:${item.type}`, item]));
    const items = [...unique.values()];

    const enabledChannels = new Set((await this.channels.listEnabled()).map((c) => c.key));
    // Kiểm TOÀN BỘ trước khi ghi: một dòng sai thì không dòng hợp lệ nào đi cùng được lọt vào.
    for (const item of items) {
      if (!enabledChannels.has(item.channelKey)) {
        throw new BusinessException(
          NotificationErrorCode.CHANNEL_NOT_FOUND,
          `Kênh ${item.channelKey} không tồn tại hoặc đang tắt`
        );
      }
      if (!item.enabled && isMandatory(item.type)) {
        throw new BusinessException(
          NotificationErrorCode.TYPE_MANDATORY,
          `Loại thông báo ${item.type} là bắt buộc, không thể tắt`
        );
      }
    }
    if (items.length === 0) return;

    // Một câu lệnh cho cả mẻ (QĐ-16).
    await this.ds.query(
      `INSERT INTO notification_preferences (user_id, channel_key, type, enabled)
       SELECT $1::uuid, v.channel_key, v.type, v.enabled
       FROM unnest($2::text[], $3::text[], $4::boolean[]) AS v(channel_key, type, enabled)
       ON CONFLICT (user_id, channel_key, type) DO UPDATE SET enabled = EXCLUDED.enabled`,
      [userId, items.map((i) => i.channelKey), items.map((i) => i.type), items.map((i) => i.enabled)]
    );
  }

  /** Upsert theo `token`: quyền sở hữu chuyển về người đăng nhập gần nhất (xem ghi chú ở migration device_tokens). */
  async registerToken(userId: string, dto: RegisterDeviceTokenDto): Promise<void> {
    await this.ds.query(
      `INSERT INTO device_tokens (user_id, token, platform) VALUES ($1, $2, $3)
       ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, last_seen_at = now()`,
      [userId, dto.token, dto.platform]
    );
  }

  /** Chỉ xoá token của chính mình: token đã chuyển sang người khác thì lệnh đăng xuất cũ không được xoá của họ. */
  async unregisterToken(userId: string, token: string): Promise<void> {
    await this.ds.query(`DELETE FROM device_tokens WHERE token = $1 AND user_id = $2`, [token, userId]);
  }
}
