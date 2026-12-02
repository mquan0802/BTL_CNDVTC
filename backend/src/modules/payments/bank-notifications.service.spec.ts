import { Logger } from '@nestjs/common';
import { BankNotificationsService, IncomingBankNotification } from './bank-notifications.service';
import { signBankNotification } from './listener-signature';

describe('BankNotificationsService — yêu cầu rác ở endpoint công khai không được ghi DB', () => {
  const body = { pkg: 'vn.test', rawText: 'TK nhan 30,000 BTL7K3M4X', postedAt: 1 };
  const rawBody = Buffer.from(JSON.stringify(body));
  const timestamp = String(Math.floor(Date.now() / 1000));

  function build(device: { id: string; revokedAt: Date | null } | null) {
    const webhookEventRepo = {
      save: jest.fn(),
      create: jest.fn((v: unknown) => v),
      query: jest.fn().mockResolvedValue([]),
      findOneOrFail: jest.fn()
    };
    const devices = {
      findById: jest.fn().mockResolvedValue(device),
      secretFor: jest.fn().mockReturnValue('secret'),
      touch: jest.fn().mockResolvedValue(undefined),
      linkedUserIds: jest.fn().mockResolvedValue([])
    };
    const service = new BankNotificationsService(webhookEventRepo as never, {} as never, devices as never, {} as never);
    return { service, webhookEventRepo };
  }

  const input = (signature: string): IncomingBankNotification => ({
    deviceId: 'device-1',
    timestamp,
    signature,
    rawBody,
    body
  });

  beforeEach(() => jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined));
  afterEach(() => jest.restoreAllMocks());

  it('UNKNOWN_DEVICE: 401, không ghi webhook_events, không chạy dọn', async () => {
    const { service, webhookEventRepo } = build(null);

    await expect(service.receive(input('x'))).rejects.toMatchObject({ errorCode: 'UNKNOWN_DEVICE' });
    expect(webhookEventRepo.save).not.toHaveBeenCalled();
    expect(webhookEventRepo.query).not.toHaveBeenCalled();
  });

  it('BAD_SIGNATURE: 401, không ghi webhook_events, không chạy dọn', async () => {
    const { service, webhookEventRepo } = build({ id: 'device-1', revokedAt: null });

    await expect(service.receive(input('chu-ky-sai'))).rejects.toMatchObject({ errorCode: 'BAD_SIGNATURE' });
    expect(webhookEventRepo.save).not.toHaveBeenCalled();
    expect(webhookEventRepo.query).not.toHaveBeenCalled();
  });

  it('thiết bị bị thu hồi vẫn ghi bằng chứng (thiết bị có thật)', async () => {
    const { service, webhookEventRepo } = build({ id: 'device-1', revokedAt: new Date() });

    await expect(service.receive(input('x'))).rejects.toMatchObject({ errorCode: 'DEVICE_REVOKED' });
    expect(webhookEventRepo.save).toHaveBeenCalledTimes(1);
  });

  it('chữ ký đúng thì mới chạy dọn rawText cũ', async () => {
    const { service, webhookEventRepo } = build({ id: 'device-1', revokedAt: null });
    webhookEventRepo.save.mockResolvedValue({ id: 'evt-1', processedAt: new Date() });

    await expect(service.receive(input(signBankNotification('secret', timestamp, rawBody)))).resolves.toBe('DUPLICATE');
    expect(webhookEventRepo.query).toHaveBeenCalledWith(expect.stringContaining('UPDATE webhook_events'));
  });
});
