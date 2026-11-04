import { Injectable, Logger } from '@nestjs/common';
import { cert, getApp, getApps, initializeApp, ServiceAccount } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import { env } from 'src/config/env';
import { aggregateTokenResults, TokenResult } from '../push-error';
import { ChannelAdapter, ChannelSendItem, ChannelSendResult } from './channel-adapter.interface';

/** Trần của một lệnh `sendEach` (tài liệu Firebase). */
const FCM_BATCH = 500;

/**
 * Kênh PUSH qua FCM. Thiếu hoặc sai credential thì KHÔNG ném lỗi (QĐ-11): ghi WARN một lần, tự
 * đánh dấu mình không sẵn sàng, và dispatcher sẽ đánh FAILED `PUSH_ADAPTER_UNAVAILABLE`.
 *
 * Dùng `sendEach` chứ không phải `sendEachForMulticast`: multicast chỉ gửi CÙNG MỘT nội dung cho
 * nhiều token, mà một mẻ của dispatcher gồm nhiều loại thông báo với nội dung riêng từng người.
 */
@Injectable()
export class PushAdapter implements ChannelAdapter {
  readonly key = 'PUSH';
  private readonly logger = new Logger(PushAdapter.name);
  private messaging: Messaging | null = null;

  constructor() {
    const raw = env.firebase.serviceAccountJson;
    if (!raw) {
      this.logger.warn('FIREBASE_SERVICE_ACCOUNT_JSON chưa cấu hình — kênh PUSH tắt, API vẫn chạy bình thường');
      return;
    }
    try {
      const app =
        getApps().length > 0 ? getApp() : initializeApp({ credential: cert(JSON.parse(raw) as ServiceAccount) });
      this.messaging = getMessaging(app);
    } catch (error) {
      this.logger.warn(
        `Khởi tạo Firebase thất bại, kênh PUSH tắt: ${error instanceof Error ? error.message : String(error)}`
      );
    }
  }

  isReady(): boolean {
    return this.messaging !== null;
  }

  async send(items: ChannelSendItem[]): Promise<ChannelSendResult[]> {
    // Một tin cho mỗi cặp (delivery, token), rồi cắt thành các lệnh ≤500.
    const flat = items.flatMap((item) => item.targets.map((token) => ({ item, token })));
    const perDelivery = new Map<string, TokenResult[]>(items.map((item) => [item.deliveryId, []]));

    for (let i = 0; i < flat.length; i += FCM_BATCH) {
      const slice = flat.slice(i, i + FCM_BATCH);
      try {
        const response = await this.messaging.sendEach(
          slice.map(({ item, token }) => ({
            token,
            notification: { title: item.title, body: item.body },
            data: item.data,
            android: { ttl: item.ttlMs, priority: 'high' as const }
          }))
        );
        response.responses.forEach((r, index) => {
          perDelivery
            .get(slice[index].item.deliveryId)
            .push({ token: slice[index].token, ok: r.success, code: r.error?.code });
        });
      } catch (error) {
        // Cả lệnh hỏng (đứt mạng, 5xx…) — không phải phán quyết về từng token. Mã (nếu có) quyết định loại lỗi.
        const code = (error as { code?: string }).code;
        for (const { item, token } of slice) perDelivery.get(item.deliveryId).push({ token, ok: false, code });
      }
    }

    return items.map((item) => {
      const verdict = aggregateTokenResults(perDelivery.get(item.deliveryId));
      return {
        deliveryId: item.deliveryId,
        outcome: verdict.outcome,
        error: verdict.error,
        deadTargets: verdict.deadTokens
      };
    });
  }
}
