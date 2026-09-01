import { LoggerService, LogLevel } from '@nestjs/common';

const LEVEL_ORDER: Record<LogLevel, number> = {
  verbose: 0,
  debug: 1,
  log: 2,
  warn: 3,
  error: 4,
  fatal: 5,
};

/**
 * Logger dùng chung cho toàn ứng dụng.
 *
 * Ở môi trường production, log được in ra dưới dạng JSON một dòng để công cụ
 * thu thập log (Loki, CloudWatch, ELK...) đọc được. Ở môi trường phát triển,
 * log in ra dạng dễ đọc cho người.
 *
 * Mức log thấp hơn ngưỡng LOG_LEVEL sẽ bị bỏ qua, nhờ vậy có thể bật log chi
 * tiết khi gỡ lỗi mà không phải sửa mã nguồn.
 */
export class AppLogger implements LoggerService {
  private readonly threshold: number;
  private readonly asJson: boolean;

  constructor(
    level: LogLevel = 'log',
    private readonly env: string = 'development',
  ) {
    this.threshold = LEVEL_ORDER[level] ?? LEVEL_ORDER.log;
    this.asJson = env === 'production';
  }

  log(message: unknown, context?: string): void {
    this.write('log', message, context);
  }

  error(message: unknown, stack?: string, context?: string): void {
    this.write('error', message, context, stack);
  }

  warn(message: unknown, context?: string): void {
    this.write('warn', message, context);
  }

  debug(message: unknown, context?: string): void {
    this.write('debug', message, context);
  }

  verbose(message: unknown, context?: string): void {
    this.write('verbose', message, context);
  }

  fatal(message: unknown, context?: string): void {
    this.write('fatal', message, context);
  }

  private write(
    level: LogLevel,
    message: unknown,
    context?: string,
    stack?: string,
  ): void {
    if (LEVEL_ORDER[level] < this.threshold) {
      return;
    }

    const timestamp = new Date().toISOString();
    const text =
      typeof message === 'string' ? message : JSON.stringify(message);

    if (this.asJson) {
      process.stdout.write(
        JSON.stringify({
          timestamp,
          level,
          context: context ?? 'Application',
          message: text,
          stack,
        }) + '\n',
      );
      return;
    }

    const line = `${timestamp} ${level.toUpperCase().padEnd(7)} [${context ?? 'Application'}] ${text}`;
    if (level === 'error' || level === 'fatal') {
      process.stderr.write(line + '\n');
      if (stack) {
        process.stderr.write(stack + '\n');
      }
    } else {
      process.stdout.write(line + '\n');
    }
  }
}
