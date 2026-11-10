import { ConfigService } from '@nestjs/config';
import { Repository } from 'typeorm';
import { PushDeviceEntity } from './entities/push-device.entity';
import { PushNotificationsService } from './push-notifications.service';

const mockSendEachForMulticast = jest.fn();

jest.mock('firebase-admin/app', () => ({
  applicationDefault: jest.fn(),
  getApps: jest.fn(() => []),
  initializeApp: jest.fn(() => ({ name: 'group-expense-notifications' }))
}));

jest.mock('firebase-admin/messaging', () => ({
  getMessaging: jest.fn(() => ({ sendEachForMulticast: mockSendEachForMulticast }))
}));

describe('PushNotificationsService', () => {
  const config = { get: jest.fn().mockReturnValue('firebase-project') };
  const deviceRepo = {
    findBy: jest.fn(),
    upsert: jest.fn(),
    delete: jest.fn()
  };
  let service: PushNotificationsService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new PushNotificationsService(
      deviceRepo as unknown as Repository<PushDeviceEntity>,
      config as unknown as ConfigService
    );
  });

  it('upserts device tokens and sends a notification to every registered device', async () => {
    deviceRepo.findBy.mockResolvedValue([{ token: 'valid-token' }, { token: 'expired-token' }]);
    mockSendEachForMulticast.mockResolvedValue({
      responses: [
        { success: true },
        { success: false, error: { code: 'messaging/registration-token-not-registered', stack: 'expired' } }
      ]
    });

    await service.registerDevice('user-id', 'device-token', 'ANDROID');
    const deliveredCount = await service.sendToUser('user-id', {
      title: 'Reminder',
      body: 'Please confirm',
      data: { type: 'RECURRING_CONFIRMATION' }
    });

    expect(deviceRepo.upsert).toHaveBeenCalledWith({ userId: 'user-id', token: 'device-token', platform: 'ANDROID' }, [
      'token'
    ]);
    expect(mockSendEachForMulticast).toHaveBeenCalledWith(
      expect.objectContaining({ tokens: ['valid-token', 'expired-token'] })
    );
    expect(deviceRepo.delete).toHaveBeenCalledTimes(1);
    expect(deliveredCount).toBe(1);
  });

  it('does not initialize Firebase when a user has no registered device', async () => {
    deviceRepo.findBy.mockResolvedValue([]);

    await expect(service.sendToUser('user-id', { title: 'Reminder', body: 'Please confirm', data: {} })).resolves.toBe(
      0
    );
    expect(mockSendEachForMulticast).not.toHaveBeenCalled();
  });
});
