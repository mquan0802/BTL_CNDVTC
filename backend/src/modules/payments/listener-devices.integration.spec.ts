import { NotFoundException } from '@nestjs/common';
import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, seedGroup } from 'src/test-support/integration-module';
import { signBankNotification } from './listener-signature';
import { ListenerDevicesService } from './listener-devices.service';

/** Một máy, nhiều tài khoản (spec cổng lắng nghe Mục 12.2, 12.4) — Postgres thật. */
describe('ListenerDevicesService — gắn, gỡ, cấp lại khoá (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let devices: ListenerDevicesService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule({ providers: [ListenerDevicesService] });
    ds = moduleRef.get(DataSource);
    devices = moduleRef.get(ListenerDevicesService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  /** Chữ ký máy đúng như Kotlin tạo cho yêu cầu gắn `userId`. */
  const proof = (secret: string, userId: string) => {
    const ts = String(Math.floor(Date.now() / 1000));
    return { ts, sig: signBankNotification(secret, ts, `link:${userId}`) };
  };

  async function twoUsersOneDevice() {
    const { userIds } = await seedGroup(ds, 3);
    const [a, b, stranger] = userIds;
    const device = await devices.register(a, 'Máy chung');
    return { a, b, stranger, device };
  }

  it('A đăng ký, B gắn bằng chữ ký máy → cả hai thấy thiết bị; đối soát nhận cả hai tài khoản', async () => {
    const { a, b, device } = await twoUsersOneDevice();
    const p = proof(device.deviceSecret, b);

    await devices.link(b, device.deviceId, p.ts, p.sig);
    await devices.link(b, device.deviceId, p.ts, p.sig); // gọi lại không sao

    expect((await devices.listMine(a)).map((d) => d.id)).toContain(device.deviceId);
    expect((await devices.listMine(b)).map((d) => d.id)).toContain(device.deviceId);
    expect((await devices.linkedUserIds(device.deviceId)).sort()).toEqual([a, b].sort());
  });

  it('chữ ký ký cho tài khoản A không gắn được tài khoản lạ', async () => {
    const { a, stranger, device } = await twoUsersOneDevice();
    const p = proof(device.deviceSecret, a);

    await expect(devices.link(stranger, device.deviceId, p.ts, p.sig)).rejects.toMatchObject({
      errorCode: 'DEVICE_PROOF_INVALID'
    });
    expect(await devices.linkedUserIds(device.deviceId)).toEqual([a]);
  });

  it('B gỡ riêng mình → A vẫn còn gắn; gỡ lần hai → 404', async () => {
    const { a, b, device } = await twoUsersOneDevice();
    const p = proof(device.deviceSecret, b);
    await devices.link(b, device.deviceId, p.ts, p.sig);

    await devices.unlink(b, device.deviceId);

    expect(await devices.listMine(b)).toEqual([]);
    expect(await devices.linkedUserIds(device.deviceId)).toEqual([a]);
    await expect(devices.unlink(b, device.deviceId)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('cấp lại khoá: trả đúng secret suy ra cho CHÍNH thiết bị; người chưa gắn hoặc thiết bị đã thu hồi → 404', async () => {
    const { a, stranger, device } = await twoUsersOneDevice();

    expect(await devices.reissue(a, device.deviceId)).toEqual(device);
    await expect(devices.reissue(stranger, device.deviceId)).rejects.toBeInstanceOf(NotFoundException);

    await devices.revoke(a, device.deviceId);
    await expect(devices.reissue(a, device.deviceId)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('tài khoản gắn sau cũng thu hồi được cả thiết bị; thiết bị thu hồi rồi thì không gắn thêm được', async () => {
    const { b, stranger, device } = await twoUsersOneDevice();
    const p = proof(device.deviceSecret, b);
    await devices.link(b, device.deviceId, p.ts, p.sig);

    await devices.revoke(b, device.deviceId);

    expect((await devices.findById(device.deviceId))?.revokedAt).toBeInstanceOf(Date);
    const q = proof(device.deviceSecret, stranger);
    await expect(devices.link(stranger, device.deviceId, q.ts, q.sig)).rejects.toBeInstanceOf(NotFoundException);
  });
});
