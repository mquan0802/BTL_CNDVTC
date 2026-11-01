import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { isUUID } from 'class-validator';
import { IsNull, Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { env } from 'src/config/env';
import { PaymentErrorCode } from './constants/payment-error-code.constant';
import { RegisteredListenerDeviceDto } from './dto/listener-device.dto';
import { ListenerDeviceUserEntity } from './entities/listener-device-user.entity';
import { ListenerDeviceEntity } from './entities/listener-device.entity';
import { deriveDeviceSecret, isTimestampFresh, verifyBankNotificationSignature } from './listener-signature';

/**
 * Danh tính thiết bị cho HMAC, thu hồi theo máy độc lập với phiên đăng nhập (spec Mục 2.2, QĐ-F′).
 * Một thiết bị gắn được nhiều tài khoản (Mục 12.2) — hai tài khoản app trên cùng một máy.
 */
@Injectable()
export class ListenerDevicesService {
  constructor(
    @InjectRepository(ListenerDeviceEntity) private readonly listenerDeviceRepo: Repository<ListenerDeviceEntity>,
    @InjectRepository(ListenerDeviceUserEntity) private readonly linkRepo: Repository<ListenerDeviceUserEntity>
  ) {}

  /**
   * Secret đi ra ở đây và ở `reissue` — không endpoint nào khác đọc được.
   * ponytail: hai câu INSERT không chung transaction; hỏng ở câu thứ hai thì còn một thiết bị không
   * ai gắn — vô hại (không ai đối soát được qua nó), người dùng bấm bật lại là xong.
   */
  async register(userId: string, label: string): Promise<RegisteredListenerDeviceDto> {
    const saved = await this.listenerDeviceRepo.save(this.listenerDeviceRepo.create({ userId, label }));
    await this.linkRepo.insert({ deviceId: saved.id, userId });
    return { deviceId: saved.id, deviceSecret: this.secretFor(saved.id) };
  }

  /** Thiết bị đã gắn tài khoản này. */
  listMine(userId: string): Promise<ListenerDeviceEntity[]> {
    return this.listenerDeviceRepo
      .createQueryBuilder('d')
      .innerJoin(ListenerDeviceUserEntity, 'l', 'l.device_id = d.id AND l.user_id = :userId', { userId })
      .orderBy('d.created_at', 'DESC')
      .getMany();
  }

  /**
   * Gắn tài khoản vào thiết bị có sẵn (Mục 12.2). Cần CẢ JWT (tài khoản đồng ý) LẪN chữ ký máy
   * trên "link:<userId>" (yêu cầu xuất phát từ đúng máy giữ secret) — thiếu chữ ký thì ai biết một
   * deviceId cũng gắn được tài khoản mình vào máy người khác từ xa.
   */
  async link(userId: string, deviceId: string, timestamp: string, signature: string): Promise<void> {
    const device = isUUID(deviceId)
      ? await this.listenerDeviceRepo.findOne({ where: { id: deviceId, revokedAt: IsNull() } })
      : null;
    if (!device) throw new NotFoundException('Không tìm thấy thiết bị');
    const proofOk =
      isTimestampFresh(timestamp, Date.now()) &&
      verifyBankNotificationSignature(this.secretFor(device.id), timestamp, Buffer.from(`link:${userId}`), signature);
    if (!proofOk) {
      throw new BusinessException(
        PaymentErrorCode.DEVICE_PROOF_INVALID,
        'Không xác minh được yêu cầu xuất phát từ thiết bị này',
        HttpStatus.FORBIDDEN
      );
    }
    if (!(await this.linkRepo.existsBy({ deviceId, userId }))) {
      await this.linkRepo.insert({ deviceId, userId });
    }
  }

  /** Gỡ RIÊNG tài khoản này khỏi thiết bị — các tài khoản khác không ảnh hưởng. */
  async unlink(userId: string, deviceId: string): Promise<void> {
    const result = isUUID(deviceId) ? await this.linkRepo.delete({ deviceId, userId }) : { affected: 0 };
    if (!result.affected) throw new NotFoundException('Tài khoản chưa gắn với thiết bị này');
  }

  /**
   * Cấp lại secret cho CHÍNH thiết bị này (Mục 12.4) — sau khi LISTENER_MASTER_KEY đổi, secret mới
   * tính lại được ngay từ deviceId nên giữ nguyên mọi tài khoản đã gắn.
   */
  async reissue(userId: string, deviceId: string): Promise<RegisteredListenerDeviceDto> {
    const device = await this.findLinked(userId, deviceId);
    if (!device || device.revokedAt) throw new NotFoundException('Không tìm thấy thiết bị');
    return { deviceId: device.id, deviceSecret: this.secretFor(device.id) };
  }

  /**
   * Thu hồi CẢ thiết bị — mọi tài khoản. Ai đã gắn cũng thu hồi được (mất máy thì ai phát hiện trước
   * bấm trước). Thiết bị mình chưa gắn trả 404 như không tồn tại. Thu hồi lần hai giữ nguyên mốc đầu.
   */
  async revoke(userId: string, deviceId: string): Promise<void> {
    const device = await this.findLinked(userId, deviceId);
    if (!device) throw new NotFoundException('Không tìm thấy thiết bị');
    if (!device.revokedAt) {
      await this.listenerDeviceRepo.update({ id: deviceId }, { revokedAt: new Date() });
    }
  }

  /** Lớp 0, kể cả thiết bị đã thu hồi — để phân biệt UNKNOWN_DEVICE với DEVICE_REVOKED (Mục 12.4). */
  findById(deviceId: string | undefined): Promise<ListenerDeviceEntity | null> {
    if (!deviceId || !isUUID(deviceId)) return Promise.resolve(null);
    return this.listenerDeviceRepo.findOne({ where: { id: deviceId } });
  }

  /**
   * Các tài khoản đang gắn — đối soát chọn trong số này (Mục 12.2). Nút Xử lý lại của admin cũng
   * dùng: sự kiện đã ký hợp lệ LÚC NHẬN nên vẫn tra được dù máy đã bị thu hồi sau đó.
   */
  async linkedUserIds(deviceId: string): Promise<string[]> {
    if (!isUUID(deviceId)) return [];
    return (await this.linkRepo.find({ where: { deviceId } })).map((l) => l.userId);
  }

  async touch(deviceId: string): Promise<void> {
    await this.listenerDeviceRepo.update({ id: deviceId }, { lastUsedAt: new Date() });
  }

  secretFor(deviceId: string): string {
    return deriveDeviceSecret(env.listener.masterKey, deviceId);
  }

  private async findLinked(userId: string, deviceId: string): Promise<ListenerDeviceEntity | null> {
    if (!isUUID(deviceId) || !(await this.linkRepo.existsBy({ deviceId, userId }))) return null;
    return this.listenerDeviceRepo.findOne({ where: { id: deviceId } });
  }
}
