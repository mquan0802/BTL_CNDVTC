import { HttpStatus, NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { env } from 'src/config/env';
import { ListenerDeviceUserEntity } from './entities/listener-device-user.entity';
import { ListenerDeviceEntity } from './entities/listener-device.entity';
import { ListenerDevicesService } from './listener-devices.service';
import { deriveDeviceSecret, signBankNotification } from './listener-signature';

const DEVICE_ID = '11111111-1111-4111-8111-111111111111';
const SECRET = deriveDeviceSecret(env.listener.masterKey, DEVICE_ID);
const now = () => String(Math.floor(Date.now() / 1000));

function build() {
  const deviceRepo = {
    create: jest.fn((v: Partial<ListenerDeviceEntity>) => Object.assign(new ListenerDeviceEntity(), v)),
    save: jest.fn((e: ListenerDeviceEntity) => Promise.resolve(Object.assign(e, { id: DEVICE_ID }))),
    findOne: jest.fn(),
    update: jest.fn()
  };
  const linkRepo = {
    insert: jest.fn(),
    existsBy: jest.fn(),
    delete: jest.fn(),
    find: jest.fn()
  };
  const service = new ListenerDevicesService(
    deviceRepo as unknown as Repository<ListenerDeviceEntity>,
    linkRepo as unknown as Repository<ListenerDeviceUserEntity>
  );
  return { deviceRepo, linkRepo, service };
}

const activeDevice = () => Object.assign(new ListenerDeviceEntity(), { id: DEVICE_ID, revokedAt: null });

describe('ListenerDevicesService', () => {
  it('đăng ký: tạo thiết bị VÀ gắn người gọi; trả secret suy ra từ khoá gốc, bảng không nhận secret', async () => {
    const { deviceRepo, linkRepo, service } = build();

    const result = await service.register('user-1', 'Samsung A54');

    expect(result).toEqual({ deviceId: DEVICE_ID, deviceSecret: SECRET });
    expect(deviceRepo.create).toHaveBeenCalledWith({ userId: 'user-1', label: 'Samsung A54' });
    expect(linkRepo.insert).toHaveBeenCalledWith({ deviceId: DEVICE_ID, userId: 'user-1' });
  });

  describe('gắn thêm tài khoản (spec Mục 12.2)', () => {
    it('chữ ký máy đúng cho đúng tài khoản → gắn', async () => {
      const { deviceRepo, linkRepo, service } = build();
      deviceRepo.findOne.mockResolvedValue(activeDevice());
      linkRepo.existsBy.mockResolvedValue(false);
      const ts = now();

      await service.link('user-2', DEVICE_ID, ts, signBankNotification(SECRET, ts, 'link:user-2'));

      expect(linkRepo.insert).toHaveBeenCalledWith({ deviceId: DEVICE_ID, userId: 'user-2' });
    });

    it('đã gắn rồi thì gọi lại không chèn thêm', async () => {
      const { deviceRepo, linkRepo, service } = build();
      deviceRepo.findOne.mockResolvedValue(activeDevice());
      linkRepo.existsBy.mockResolvedValue(true);
      const ts = now();

      await service.link('user-2', DEVICE_ID, ts, signBankNotification(SECRET, ts, 'link:user-2'));

      expect(linkRepo.insert).not.toHaveBeenCalled();
    });

    it('chữ ký ký cho tài khoản khác → 403 DEVICE_PROOF_INVALID, không gắn', async () => {
      const { deviceRepo, linkRepo, service } = build();
      deviceRepo.findOne.mockResolvedValue(activeDevice());
      const ts = now();

      const attempt = service.link('user-3', DEVICE_ID, ts, signBankNotification(SECRET, ts, 'link:user-2'));

      await expect(attempt).rejects.toMatchObject({ errorCode: 'DEVICE_PROOF_INVALID', status: HttpStatus.FORBIDDEN });
      await expect(attempt).rejects.toBeInstanceOf(BusinessException);
      expect(linkRepo.insert).not.toHaveBeenCalled();
    });

    it('chữ ký đúng nhưng ký 10 phút trước → 403', async () => {
      const { deviceRepo, linkRepo, service } = build();
      deviceRepo.findOne.mockResolvedValue(activeDevice());
      const old = String(Math.floor(Date.now() / 1000) - 600);

      await expect(
        service.link('user-2', DEVICE_ID, old, signBankNotification(SECRET, old, 'link:user-2'))
      ).rejects.toMatchObject({ errorCode: 'DEVICE_PROOF_INVALID' });
      expect(linkRepo.insert).not.toHaveBeenCalled();
    });

    it('thiết bị không có hoặc đã thu hồi → 404', async () => {
      const { deviceRepo, service } = build();
      deviceRepo.findOne.mockResolvedValue(null);
      const ts = now();

      await expect(
        service.link('user-2', DEVICE_ID, ts, signBankNotification(SECRET, ts, 'link:user-2'))
      ).rejects.toBeInstanceOf(NotFoundException);
    });
  });

  it('gỡ tài khoản chưa gắn → 404', async () => {
    const { linkRepo, service } = build();
    linkRepo.delete.mockResolvedValue({ affected: 0 });

    await expect(service.unlink('user-2', DEVICE_ID)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('thu hồi lần hai không ghi đè mốc thu hồi đầu', async () => {
    const { deviceRepo, linkRepo, service } = build();
    linkRepo.existsBy.mockResolvedValue(true);
    deviceRepo.findOne.mockResolvedValue(
      Object.assign(new ListenerDeviceEntity(), { id: DEVICE_ID, revokedAt: new Date('2026-10-20T00:00:00Z') })
    );

    await service.revoke('user-1', DEVICE_ID);

    expect(deviceRepo.update).not.toHaveBeenCalled();
  });

  it('thu hồi thiết bị mình chưa gắn → 404, không cập nhật gì', async () => {
    const { deviceRepo, linkRepo, service } = build();
    linkRepo.existsBy.mockResolvedValue(false);

    await expect(service.revoke('user-2', DEVICE_ID)).rejects.toBeInstanceOf(NotFoundException);
    expect(deviceRepo.update).not.toHaveBeenCalled();
  });

  it('lớp 0: X-Device-Id thiếu hoặc không đúng dạng UUID thì coi như không tồn tại, không truy vấn DB', async () => {
    const { deviceRepo, service } = build();

    expect(await service.findById('khong-phai-uuid')).toBeNull();
    expect(await service.findById(undefined)).toBeNull();
    expect(deviceRepo.findOne).not.toHaveBeenCalled();
  });
});
