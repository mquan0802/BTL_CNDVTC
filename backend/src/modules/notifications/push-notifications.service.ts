import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { applicationDefault, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging, MulticastMessage } from 'firebase-admin/messaging';
import { In, Repository } from 'typeorm';
import { InjectRepository } from '@nestjs/typeorm';
import { PushDeviceEntity, PushPlatform } from './entities/push-device.entity';

export interface PushNotification {
  title: string;
  body: string;
  data: Record<string, string>;
}

const MAX_MULTICAST_TOKENS = 500;
const INVALID_TOKEN_CODES = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered'
]);

@Injectable()
export class PushNotificationsService {
  private readonly logger = new Logger(PushNotificationsService.name);
  private messaging: Messaging | undefined;

  constructor(
    @InjectRepository(PushDeviceEntity) private readonly deviceRepo: Repository<PushDeviceEntity>,
    private readonly config: ConfigService
  ) {}

  async registerDevice(userId: string, token: string, platform: PushPlatform): Promise<void> {
    await this.deviceRepo.upsert({ userId, token, platform }, ['token']);
  }

  async unregisterAllDevices(userId: string): Promise<void> {
    await this.deviceRepo.delete({ userId });
  }

  async sendToUser(userId: string, notification: PushNotification): Promise<number> {
    const devices = await this.deviceRepo.findBy({ userId });
    if (devices.length === 0) return 0;

    const messaging = this.getMessaging();
    let deliveredCount = 0;
    let firstTransientError: unknown;

    for (let offset = 0; offset < devices.length; offset += MAX_MULTICAST_TOKENS) {
      const batch = devices.slice(offset, offset + MAX_MULTICAST_TOKENS);
      const message: MulticastMessage = {
        tokens: batch.map((device) => device.token),
        notification: { title: notification.title, body: notification.body },
        android: { notification: { channelId: 'recurring_reminders' } },
        data: notification.data
      };
      const result = await messaging.sendEachForMulticast(message);
      const invalidTokens: string[] = [];

      result.responses.forEach((response, index) => {
        if (response.success) {
          deliveredCount += 1;
          return;
        }

        const code = response.error?.code;
        if (code && INVALID_TOKEN_CODES.has(code)) {
          invalidTokens.push(batch[index].token);
          return;
        }

        const error = response.error ?? new Error('Firebase Cloud Messaging rejected a notification without an error');
        this.logger.error(`Gửi push notification thất bại với mã ${code ?? 'unknown'}`, error.stack);
        firstTransientError ??= error;
      });

      if (invalidTokens.length > 0) {
        await this.deviceRepo.delete({ userId, token: In(invalidTokens) });
      }
    }

    if (deliveredCount === 0 && firstTransientError) throw firstTransientError;
    return deliveredCount;
  }

  private getMessaging(): Messaging {
    if (this.messaging) return this.messaging;
    const projectId = this.config.get<string>('firebase.projectId');
    if (!projectId) {
      throw new Error('Thiếu FIREBASE_PROJECT_ID để gửi thông báo qua Firebase Cloud Messaging');
    }

    const appName = 'group-expense-notifications';
    const app =
      getApps().find((registeredApp) => registeredApp.name === appName) ??
      initializeApp({ credential: applicationDefault(), projectId }, appName);
    this.messaging = getMessaging(app);
    return this.messaging;
  }
}
