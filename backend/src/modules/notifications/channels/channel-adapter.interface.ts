/** Một lần gửi cho một người qua một kênh. `targets` là địa chỉ của người đó trên kênh (PUSH: token FCM). */
export interface ChannelSendItem {
  deliveryId: string;
  userId: string;
  title: string;
  body: string;
  /** Tham số deep link; giá trị bắt buộc là chuỗi. */
  data: Record<string, string>;
  /** Thời gian còn lại tới `expires_at` — khai cho kênh để nó tự bỏ gói tin nếu máy offline quá lâu. */
  ttlMs: number;
  targets: string[];
}

export interface ChannelSendResult {
  deliveryId: string;
  outcome: 'SENT' | 'TRANSIENT' | 'PERMANENT';
  error: string | null;
  /** Địa chỉ không bao giờ dùng lại được — dispatcher xoá khỏi `device_tokens`. */
  deadTargets: string[];
}

/**
 * Một cổng gửi. Adapter KHÔNG chạm DB: dispatcher nạp `targets` và ghi kết quả.
 * ponytail: dispatcher hiện nạp token FCM cho mọi kênh vì chỉ có PUSH. Khi thêm EMAIL, đưa việc tìm
 * địa chỉ vào adapter (thêm `resolveTargets`) thay vì thêm nhánh `if (channel === ...)` ở dispatcher.
 */
export interface ChannelAdapter {
  readonly key: string;
  /** false khi thiếu credential — dispatcher đánh FAILED thay vì gọi `send` (QĐ-11). */
  isReady(): boolean;
  send(items: ChannelSendItem[]): Promise<ChannelSendResult[]>;
}

export const CHANNEL_ADAPTERS = Symbol('CHANNEL_ADAPTERS');
