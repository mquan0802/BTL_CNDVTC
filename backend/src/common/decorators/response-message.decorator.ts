import { SetMetadata } from '@nestjs/common';

/**
 * Gắn message tùy chỉnh cho response thành công, được
 * TransformInterceptor đọc ra và thêm vào body thay vì để trống.
 */
export const RESPONSE_MESSAGE_KEY = 'responseMessage';
export const ResponseMessage = (message: string) => SetMetadata(RESPONSE_MESSAGE_KEY, message);
