export const InviteErrorCode = {
  /** Token sai, hết hạn hoặc đã thu hồi — cố ý không phân biệt để tránh dò token. */
  INVITE_INVALID: 'INVITE_INVALID',
  QR_EXPIRY_INVALID: 'QR_EXPIRY_INVALID',
  LINK_EXPIRY_INVALID: 'LINK_EXPIRY_INVALID',
  JOIN_REQUEST_ALREADY_PENDING: 'JOIN_REQUEST_ALREADY_PENDING',
  JOIN_REQUEST_NOT_PENDING: 'JOIN_REQUEST_NOT_PENDING'
} as const;
