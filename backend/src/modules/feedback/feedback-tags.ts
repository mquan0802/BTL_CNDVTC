/** Nhãn phản hồi — phải khớp `contracts/feedback-tags.json` (có test). DB lưu mã, không lưu tên hiển thị. */
export const FEEDBACK_TAG_KEYS = ['BUG', 'POOR_UX', 'SLOW', 'FEATURE_REQUEST', 'PRAISE', 'OTHER'] as const;

export type FeedbackTag = (typeof FEEDBACK_TAG_KEYS)[number];
