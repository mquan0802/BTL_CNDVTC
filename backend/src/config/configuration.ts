import { env } from './env';

/**
 * Factory cho NestJS ConfigModule.
 *
 * Giá trị thực tế nằm hết trong `src/config/env.ts`.
 * File này chỉ là cầu nối để ConfigModule.forRoot({ load: [configuration] }) hoạt động.
 *
 * Ở mọi nơi khác, import trực tiếp:
 *   import { env } from 'src/config/env';
 */
export default () => env;
