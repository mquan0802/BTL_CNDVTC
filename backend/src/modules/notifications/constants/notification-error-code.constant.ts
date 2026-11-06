export const NotificationErrorCode = {
  TYPE_MANDATORY: 'NOTIFICATION_TYPE_MANDATORY',
  CHANNEL_NOT_FOUND: 'NOTIFICATION_CHANNEL_NOT_FOUND',
  CHANNEL_NO_ADAPTER: 'NOTIFICATION_CHANNEL_NO_ADAPTER',
  CHANNEL_KEY_EXISTS: 'NOTIFICATION_CHANNEL_KEY_EXISTS'
} as const;

export type NotificationErrorCode = (typeof NotificationErrorCode)[keyof typeof NotificationErrorCode];
